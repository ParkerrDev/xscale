#!/bin/bash
# Puts xscale in place on Omarchy:
#
#   curl -fsSL https://raw.githubusercontent.com/ParkerrDev/xscale/master/install.sh | bash
#   ./install.sh                  the same, from a clone
#   ./install.sh --no-packages    the links only; `xscale install` later
#
# It links, with no root (each a symlink into this folder):
#
#   ~/.local/bin/xscale                          the command
#   ~/.config/hypr/xscale.lua                    xwayland.scale, and the toolkit
#                                                settings at every login
#   ~/.config/hypr/xscale-early.lua              Omarchy's GDK_SCALE left out,
#                                                which xscale's settings replace
#   ~/.config/uwsm/env.d/50-xscale               Steam's scale for the whole
#                                                session, from its start
#   ~/.config/omarchy/hooks/post-update.d/40-xscale.sh
#                                                xscale's packages back after an
#                                                update replaced them; 40, so it
#                                                runs before the hooks that build
#                                                plugins against Hyprland
#
# and adds marked blocks to the existing Hyprland configuration: one at the end,
# and on Lua one before Omarchy's defaults, which set GDK_SCALE as they load.
# Then `xscale install` puts xscale's Hyprland and Xwayland in place of Arch's
# (sudo pacman -U). Log out and back in after it. It is safe to run again, and
# `xscale uninstall` takes all of it back.
set -euo pipefail

# From a pipe there is no folder beside this script: xscale is cloned first,
# and its installer reads the terminal, where pacman asks its questions.
if [ ! -f "$(dirname "$(readlink -f "$0")")/bin/xscale" ]; then
  dest=${XSCALE_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/xscale}
  command -v git >/dev/null || { echo "xscale needs git" >&2; exit 1; }
  if [ -d "$dest/.git" ]; then
    echo "Updating $dest"
    git -C "$dest" pull --quiet --ff-only
  else
    echo "Fetching xscale into $dest"
    git clone --quiet https://github.com/ParkerrDev/xscale "$dest"
  fi
  if (exec </dev/tty) 2>/dev/null; then
    exec "$dest/install.sh" "$@" </dev/tty
  fi
  exec "$dest/install.sh" "$@" </dev/null
fi

ROOT=$(dirname "$(readlink -f "$0")")
CONFIG=${XDG_CONFIG_HOME:-$HOME/.config}
HYPRLAND_LUA=$CONFIG/hypr/hyprland.lua
HYPRLAND_CONF=$CONFIG/hypr/hyprland.conf

packages=yes
case ${1:-} in
  --no-packages) packages=no ;;
  "") ;;
  *)
    awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0" >&2
    exit 2
    ;;
esac

if ! command -v hyprctl >/dev/null || ! command -v pacman >/dev/null; then
  echo "xscale needs Hyprland and pacman" >&2
  exit 1
fi

link() {
  local target=$1 name=$2
  mkdir -p "$(dirname "$name")"
  if [ -e "$name" ] && [ ! -L "$name" ]; then
    mv "$name" "$name.pre-xscale"
    echo "kept $name as $name.pre-xscale"
  fi
  ln -sfn "$target" "$name"
}

link "$ROOT/bin/xscale" "$HOME/.local/bin/xscale"
link "$ROOT/hypr/xscale.lua" "$CONFIG/hypr/xscale.lua"
link "$ROOT/hypr/xscale-early.lua" "$CONFIG/hypr/xscale-early.lua"
# the hook was 50-xscale.sh, which ran after plugin hooks of the same number
old_hook=$CONFIG/omarchy/hooks/post-update.d/50-xscale.sh
if [ -L "$old_hook" ] && [ "$(readlink -f "$old_hook")" = "$ROOT/hooks/post-update.sh" ]; then rm -f "$old_hook"; fi
link "$ROOT/hooks/post-update.sh" "$CONFIG/omarchy/hooks/post-update.d/40-xscale.sh"
link "$ROOT/session/uwsm-env" "$CONFIG/uwsm/env.d/50-xscale"

if [ -f "$HYPRLAND_LUA" ]; then
  # Run again at every reload (require would keep the first run), right before
  # Omarchy's defaults
  if ! grep -q '^-- >>> xscale: before' "$HYPRLAND_LUA"; then
    if grep -q '^require("default\.hypr\.omarchy")' "$HYPRLAND_LUA"; then
      awk '!done && /^require\("default\.hypr\.omarchy"\)/ {
             print "-- >>> xscale: before Omarchy'"'"'s defaults (install.sh adds this block, uninstall.sh removes it)"
             print "package.loaded[\"hypr.xscale-early\"] = nil"
             print "if package.searchpath(\"hypr.xscale-early\", package.path) then require(\"hypr.xscale-early\") end"
             print "-- <<< xscale"
             done = 1
           }
           { print }' "$HYPRLAND_LUA" >"$HYPRLAND_LUA.xscale-tmp"
      cat "$HYPRLAND_LUA.xscale-tmp" >"$HYPRLAND_LUA"
      rm "$HYPRLAND_LUA.xscale-tmp"
    else
      echo "No require(\"default.hypr.omarchy\") in $HYPRLAND_LUA: Omarchy's GDK_SCALE stays, and X11 apps that read it come out twice their size" >&2
    fi
  fi
  if ! grep -q '^-- >>> xscale (' "$HYPRLAND_LUA"; then
    cat >>"$HYPRLAND_LUA" <<'LUA'

-- >>> xscale (install.sh adds this block, uninstall.sh removes it)
if package.searchpath("hypr.xscale", package.path) then require("hypr.xscale") end
-- <<< xscale
LUA
  fi
elif [ -f "$HYPRLAND_CONF" ]; then
  if ! grep -q '^# >>> xscale' "$HYPRLAND_CONF"; then
    cat >>"$HYPRLAND_CONF" <<'CONF'

# >>> xscale (install.sh adds this block, uninstall.sh removes it)
exec = ~/.local/bin/xscale settings --hyprlang
# <<< xscale
CONF
  fi
else
  echo "Run install.sh again once your Hyprland config exists in $CONFIG/hypr." >&2
fi
echo "xscale is linked."

if [ "$packages" = yes ]; then
  "$ROOT/bin/xscale" install
else
  echo "xscale's Hyprland and Xwayland: xscale install"
fi
