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
  lua - "$config" <<'LUA'
local load_module = require
function require(name)
  if name == "hypr.xscale" then return load_module(name) end
end
local scale, binding, rule, start
hl = {
  get_config = function() return true end,
  config = function(value) scale = value.xwayland.scale end,
  window_rule = function(value) rule = value.xwayland_unscaled end,
  dsp = { window = { set_prop = function(value) return value end } },
  bind = function(key, action) binding = {key, action.prop} end,
  on = function(event, callback) if event == "hyprland.start" then start = callback end end,
  exec_cmd = function(cmd) assert(cmd == os.getenv("HOME") .. "/.local/bin/xscale settings") end,
}
dofile(arg[1])
assert(scale == -1 and rule and binding[1] == "SUPER + ALT + X" and binding[2] == "xwayland_unscaled")
start()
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
"$root/uninstall.sh"
cmp "$config" "$upstream/config/hypr/$entry"
test ! -L "$XDG_CONFIG_HOME/omarchy/hooks/post-update.d/40-xscale.sh"
echo "Verified installation, session configuration, update hook and removal with $entry"
