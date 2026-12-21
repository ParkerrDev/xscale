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
