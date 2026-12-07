#!/bin/bash
# Takes xscale's links, its block in hyprland.lua and the settings it wrote
# away again. The packages stay as they are: `xscale uninstall` runs this after
# `xscale restore`, which puts Arch's Hyprland and Xwayland back.
set -euo pipefail

ROOT=$(dirname "$(readlink -f "$0")")
CONFIG=${XDG_CONFIG_HOME:-$HOME/.config}

unlink_ours() {
  local name=$1
  if [ -L "$name" ] && [[ "$(readlink "$name")" == "$ROOT"/* ]]; then
    rm "$name"
    [ -e "$name.pre-xscale" ] && mv "$name.pre-xscale" "$name"
  fi
  return 0
}

unlink_ours "$HOME/.local/bin/xscale"
unlink_ours "$CONFIG/hypr/xscale.lua"
unlink_ours "$CONFIG/hypr/xscale-early.lua"
unlink_ours "$CONFIG/omarchy/hooks/post-update.d/50-xscale.sh"
unlink_ours "$CONFIG/omarchy/hooks/post-update.d/40-xscale.sh"
unlink_ours "$CONFIG/uwsm/env.d/50-xscale"

for config in "$CONFIG/hypr/hyprland.lua" "$CONFIG/hypr/hyprland.conf"; do
  [ -f "$config" ] || continue
  grep -Eq '^(--|#) >>> xscale' "$config" || continue
  # the blocks, and the empty line install.sh put before the one at the end
  awk '/^(--|#) >>> xscale/ { if (held_set && (held != "" || /^-- >>> xscale: before/)) print held; held_set = 0; skip = 1; next }
       skip { if (/^(--|#) <<< xscale/) skip = 0; next }
       { if (held_set) print held; held = $0; held_set = 1 }
       END { if (held_set) print held }' "$config" >"$config.xscale-tmp"
  cat "$config.xscale-tmp" >"$config"
  rm "$config.xscale-tmp"
done

rm -rf "$CONFIG/xscale"

if grep -qE -- '-[0-9]+\.[0-9]+$' <<<"$(LC_ALL=C pacman -Q hyprland xorg-xwayland 2>/dev/null)"; then
  echo "xscale is unlinked. Its Hyprland and Xwayland are still installed: $ROOT/bin/xscale restore puts Arch's back"
else
  echo "xscale is unlinked."
fi
