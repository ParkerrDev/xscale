#!/bin/bash
# Exercise xscale against a checkout of Omarchy's actual session configuration.
set -euo pipefail
upstream=$(realpath "${1:?pass an Omarchy checkout}")
root=$(dirname "$(dirname "$(readlink -f "$0")")")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" OMARCHY_PATH="$upstream"
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" XDG_CACHE_HOME="$HOME/.cache"
mkdir -p "$XDG_CONFIG_HOME/hypr" "$tmp/bin"
export PATH="$tmp/bin:$PATH"
cat >"$tmp/bin/pacman" <<'SH'
#!/bin/sh
echo "$*" >>"$HOME/pacman.calls"
exit 1
SH
cat >"$tmp/bin/hyprctl" <<'SH'
#!/bin/sh
case "$1" in
  getoption) echo '{"set":false,"float":0}' ;;
  binds) echo "${BINDS:-[]}" ;;
  reload) echo reload >>"$HOME/reloads" ;;
  -j) echo "${OPTION:-no such option}" ;;
  keyword) echo "$*" >>"$HOME/keywords"; echo ok ;;
  *) exit 1 ;;
esac
SH
printf '#!/bin/sh\nexit 1\n' >"$tmp/bin/sudo"
chmod +x "$tmp/bin/"*

if [ -f "$upstream/config/hypr/hyprland.lua" ]; then
  entry=hyprland.lua
else
  entry=hyprland.conf
fi
config="$XDG_CONFIG_HOME/hypr/$entry"
cp "$upstream/config/hypr/$entry" "$config"
"$root/install.sh" --no-packages
cp "$config" "$tmp/installed"
"$root/install.sh" --no-packages
cmp "$config" "$tmp/installed"

if [ "$entry" = hyprland.lua ]; then
  # Run upstream's module path setup and xscale. Other desktop modules need a compositor.
  grep -Fxq -- '-- <<< xscale' <<<"$(grep -B1 -F 'require("default.hypr.omarchy")' "$config")"
  lua - "$config" "$upstream/default/hypr/monitors.lua" <<'LUA'
local load_module = require
function require(name)
  if name == "hypr.xscale" or name == "hypr.xscale-early" then return load_module(name) end
end
local scale, binding, rule, start, envs, execs = nil, nil, nil, nil, {}, {}
hl = {
  get_config = function() return true end,
  env = function(name, value) envs[name] = value end,
  monitor = function() end,
  config = function(value) scale = value.xwayland.scale end,
  window_rule = function(value) rule = value.xwayland_unscaled end,
  dsp = { window = { set_prop = function(value) return value end } },
  bind = function(key, action) binding = {key, action.prop} end,
  on = function(event, callback) if event == "hyprland.start" then start = callback end end,
  exec_cmd = function(cmd) execs[#execs + 1] = cmd end,
}
-- twice, as a reload runs it again: the env filter must not wrap itself
dofile(arg[1])
dofile(arg[1])
assert(scale == -1 and rule and binding[1] == "SUPER + ALT + X" and binding[2] == "xwayland_unscaled")
-- Omarchy's defaults set GDK_SCALE: left out; anything else, and the user's own, kept
-- Omarchy's own file where it has one (not every branch does), else a stand-in
local defaults = io.open(arg[2]) and assert(loadfile(arg[2]))
  or load('hl.env("GDK_SCALE", "2")', "@" .. arg[2])
defaults()
assert(envs.GDK_SCALE == nil, "Omarchy's GDK_SCALE got through")
hl.env("XSCALE_TEST", "1")
load('hl.env("GDK_SCALE", "3")', "@" .. os.getenv("HOME") .. "/.config/hypr/monitors.lua")()
assert(envs.XSCALE_TEST == "1" and envs.GDK_SCALE == "3", "the user's own environment was dropped")
start()
assert(execs[#execs] == os.getenv("HOME") .. "/.local/bin/xscale settings")
LUA
else
  grep -Fxq 'exec = ~/.local/bin/xscale settings --hyprlang' "$config"
  # Stop at the first monitor query so the test never changes a live X display.
  for option in 'no such option' '{"bool":true}'; do
    if OPTION="$option" "$HOME/.local/bin/xscale" settings --hyprlang >"$tmp/log" 2>&1; then exit 1; fi
    grep -Fq 'no Hyprland to ask' "$tmp/log"
    if [ "$option" = 'no such option' ]; then
      [ ! -e "$HOME/keywords" ]
    else
      grep -Fxq "keyword source $root/hypr/xscale.conf" "$HOME/keywords"
    fi
  done
fi

mkdir -p "$XDG_STATE_HOME/xscale"
touch "$XDG_STATE_HOME/xscale/packages"
"$upstream/bin/omarchy-hook" post-update
grep -Fxq -- '-Q hyprland' "$HOME/pacman.calls"
if [ "$entry" = hyprland.lua ]; then
  export HYPRLAND_INSTANCE_SIGNATURE=test
  BINDS=$(jq -nc '["Q","R","M"] | map({key:.,modmask:64,description:""})')
  export BINDS
  "$upstream/bin/omarchy-hook" post-update
  grep -Fxq reload "$HOME/reloads"
  BINDS=$(jq -c '. + [{key:"X",modmask:72,description:"custom"}]' <<<"$BINDS")
  "$upstream/bin/omarchy-hook" post-update
  test "$(wc -l <"$HOME/reloads")" -eq 1
fi
"$root/uninstall.sh"
cmp "$config" "$upstream/config/hypr/$entry"
test ! -L "$XDG_CONFIG_HOME/omarchy/hooks/post-update.d/40-xscale.sh"
echo "Verified installation, session configuration, update hook and removal with $entry"
