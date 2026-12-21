#!/bin/bash
# xscale, after `omarchy update` (install.sh links it into
# ~/.config/omarchy/hooks/post-update.d). When Arch or Omarchy releases a new
# Hyprland or Xwayland, the update replaces xscale's build; this puts xscale's
# build of the new release back. That is this repository's prebuilt package, a
# download, with the sudo the update already asked for. When sudo has closed,
# or there is no prebuilt package for that release yet (this repository builds
# each within hours), it says what to run instead. It never fails the update.
STATE=${XDG_STATE_HOME:-$HOME/.local/state}/xscale
xscale=$(dirname "$(dirname "$(readlink -f "$0")")")/bin/xscale

# only where xscale's packages were installed and not restored since
[ -e "$STATE/packages" ] || exit 0

# Hyprland can read Lua while pacman is replacing Omarchy's defaults.
# Retry once only for its emergency bindings and an unset xscale option.
# A config reload leaves native plugins mapped in the running compositor.
config=${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland.lua
if [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && [ -f "$config" ] &&
  grep -q '^-- >>> xscale (' "$config" &&
  timeout 5 hyprctl getoption xwayland:scale -j 2>/dev/null |
    jq -e '.set == false and .float == 0' >/dev/null &&
  timeout 5 hyprctl binds -j 2>/dev/null |
    jq -e 'map(.key) == ["Q","R","M"] and all(.[]; .modmask == 64 and .description == "")' >/dev/null; then
  echo "xscale: Hyprland has only emergency bindings. Reading the installed configuration again."
  timeout 10 hyprctl reload || echo "xscale: could not reload the Hyprland configuration"
fi

# what no longer scales X11 apps: xscale's build replaced by the
# repositories', unless that is an Omarchy Hyprland with xwayland:scale itself
mapfile -t replaced < <("$xscale" check)
[ "${#replaced[@]}" -eq 0 ] && exit 0

echo "xscale: the update replaced xscale's ${replaced[*]}"
# Each release is independent. A missing Xwayland must not keep the
# Hyprland build from reaching later hooks that compile native plugins.
for name in "${replaced[@]}"; do
  if sudo -n true 2>/dev/null &&
    "$xscale" install --only="$name" --no-build --noconfirm; then
    continue
  fi
  echo "xscale: $name is pending. The next update retries it, or run xscale install --only=$name."
done
exit 0
