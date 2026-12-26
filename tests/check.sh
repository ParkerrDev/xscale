#!/bin/bash
# `xscale check` and `xscale status` against stand-in pacman and Hyprland:
# which installed packages count as scaling X11 apps.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"

# stand-in pacman: -Q/-Qi from $HAVE_* and $PACKAGER, -Si from $SYNC_* and $REPO
cat >"$tmp/bin/pacman" <<'SH'
#!/bin/bash
var() { local n=${2//-/_}; eval "printf '%s' \"\${$1_$n:-}\""; }
case $1 in
  -Q) v=$(var HAVE "$2"); [ -n "$v" ] || exit 1; echo "$2 $v" ;;
  -Qi) v=$(var HAVE "$2"); [ -n "$v" ] || exit 1
       echo "Name            : $2"; echo "Packager        : $(var PACKAGER "$2")" ;;
  -Si) v=$(var SYNC "$2"); [ -n "$v" ] || exit 1
       echo "Repository      : $(var REPO "$2")"; echo "Version         : $v" ;;
  -T) exit 0 ;;
esac
SH
chmod +x "$tmp/bin/pacman"
export PATH="$tmp/bin:$PATH" XDG_STATE_HOME=$tmp/state XDG_CACHE_HOME=$tmp/cache XDG_CONFIG_HOME=$tmp/config
# Every run builds the channel's version, pinned or not. Broken metadata and locks fail.
(
  cp "$root/pkg/ci-target" "$tmp/"
  printf 'omarchy hyprland 1.0-2 %040d\narch hyprland 1.0-1 %040d\n' 1 2 >"$tmp/recipes.lock"
  export REPO_hyprland=omarchy
  target() { SYNC_hyprland=$1 "$tmp/ci-target" hyprland "${2-edge}"; }
  [ "$(target 1.0-2)" = omarchy ]
  [ "$(GITHUB_EVENT_NAME=schedule target 1.0-3)" = omarchy ] # unpinned: resolved, never deferred
  [ "$(REPO_hyprland=extra target 1.0-1)" = skip ]
  [ "$(REPO_hyprland=extra target 1.0-1 '')" = arch ]
  if target '' || target invalid; then exit 1; fi
  printf 'omarchy hyprland 1.0-2 %040d\n' 3 >>"$tmp/recipes.lock"
  if target 1.0-3; then exit 1; fi
  echo "ok   recipe discovery builds unpinned versions"
)
fail=0
status_has() { # status_has TEXT WHAT
  local out
  out=$("$root/bin/xscale" status)
  if grep -qF -- "$1" <<<"$out"; then echo "ok   $2"; else echo "FAIL $2: no '$1' in: $out"; fail=1; fi
}
expect() {
  local want=$1 got
  got=$("$root/bin/xscale" check | tr '\n' ' ' || true)
  if [ "$got" = "$want" ]; then echo "ok   $2"; else echo "FAIL $2: wanted '$want', got '$got'"; fail=1; fi
}
hyprland() { # a Hyprland binary with or without xwayland:scale
  if [ "$1" = yes ]; then echo 'xwayland:unscaled_windows' >"$tmp/bin/Hyprland"; else echo 'xwayland:enabled' >"$tmp/bin/Hyprland"; fi
  chmod +x "$tmp/bin/Hyprland"
}
export HAVE_xorg_xwayland=24.1.14-1.1 SYNC_xorg_xwayland=24.1.14-1 REPO_xorg_xwayland=extra
export PACKAGER_xorg_xwayland="xscale" PACKAGER_hyprland="Omarchy <pkgs@omarchy.org>"

hyprland yes; export HAVE_hyprland=0.56.2-8 SYNC_hyprland=0.56.2-4 REPO_hyprland=extra
expect "" "an Omarchy Hyprland with xwayland:scale, newer than Arch's"
status_has "0.56.2-8 (Omarchy's), with xwayland:scale" "status names it"

export SYNC_hyprland=0.57.2-9 REPO_hyprland=omarchy
expect "hyprland " "an Omarchy Hyprland older than the repositories' one"
status_has "omarchy has 0.57.2-9" "status names the newer one"

hyprland no; export HAVE_hyprland=0.57.2-9
expect "hyprland " "an Omarchy Hyprland without xwayland:scale"

export HAVE_hyprland=0.57.2-9.8 PACKAGER_hyprland="xscale"
expect "" "xscale's Hyprland"

export HAVE_hyprland=0.57.2-9.7
expect "hyprland " "a patched Hyprland with an older xscale revision"
export SYNC_hyprland=0.57.2-12 HAVE_hyprland=0.57.2-9.8
expect "hyprland " "a patched Hyprland behind the edge channel"

# an Omarchy hotfix has a dotted release number of its own
hyprland no; export HAVE_hyprland=0.57.2-12.1 SYNC_hyprland=0.57.2-12.1 PACKAGER_hyprland="Omarchy <pkgs@omarchy.org>"
expect "hyprland " "an Omarchy hotfix Hyprland is not xscale's"
status_has "0.57.2-12.1 (Omarchy's), without xwayland:scale" "status names the hotfix Omarchy's"
export HAVE_hyprland=0.57.2-12.8 PACKAGER_hyprland="xscale"
expect "hyprland " "xscale's Hyprland behind an Omarchy hotfix"
status_has "0.57.2-12.8 (xscale's), omarchy has 0.57.2-12.1" "status names the hotfix"
export HAVE_hyprland=0.57.2-12.18
expect "" "xscale's Hyprland for an Omarchy hotfix"
status_has "0.57.2-12.18 (xscale's)" "status names xscale's hotfix build"

export HAVE_hyprland=0.57.2-2 SYNC_hyprland=0.57.2-2 REPO_hyprland=extra PACKAGER_hyprland="Arch"
hyprland yes
expect "hyprland " "Arch's Hyprland, whatever its binary says"

export HAVE_xorg_xwayland=24.1.14-1 HAVE_hyprland=0.57.2-2.8
expect "xorg-xwayland " "Arch's Xwayland"

# Capture the installer's release lookup before it can install anything.
cat >"$tmp/bin/curl" <<'SH'
#!/bin/bash
printf '%s\n' "${!#}" >"$XDG_CACHE_HOME/request"
exit 1
SH
chmod +x "$tmp/bin/curl"
export HAVE_xorg_xwayland=24.1.14-1.1 XSCALE_REPO=ParkerrDev/xscale
for release in 0.56.2-4.6 0.57.0-1.8; do
  export HAVE_hyprland=${release%.*} SYNC_hyprland=${release%.*}
  rm -f "$XDG_CACHE_HOME/request"
  "$root/bin/xscale" install --no-build >"$tmp/install.log" 2>&1 || true
  url="https://github.com/$XSCALE_REPO/releases/download/hyprland-$release/hyprland-$release-$(uname -m).pkg.tar.zst"
  if grep -Fxq "$url" "$XDG_CACHE_HOME/request"; then
    echo "ok   installer selects Hyprland $release"
  else
    cat "$tmp/install.log" >&2
    echo "FAIL installer requested the wrong release for $SYNC_hyprland"
    fail=1
  fi
done
# xscale's build of the release an Omarchy hotfix fixes moves to the hotfix's
export SYNC_hyprland=0.57.2-12.1 REPO_hyprland=omarchy HAVE_hyprland=0.57.2-12.8 PACKAGER_hyprland="xscale"
rm -f "$XDG_CACHE_HOME/request"
"$root/bin/xscale" install --no-build >"$tmp/install.log" 2>&1 || true
url="https://github.com/$XSCALE_REPO/releases/download/hyprland-omarchy-0.57.2-12.18/hyprland-0.57.2-12.18-$(uname -m).pkg.tar.zst"
if grep -Fxq "$url" "$XDG_CACHE_HOME/request"; then
  echo "ok   installer selects Omarchy's hotfix Hyprland 0.57.2-12.18"
else
  cat "$tmp/install.log" >&2
  echo "FAIL installer requested the wrong release for Omarchy's hotfix"
  fail=1
fi

# No real elevation or remote verification in these tests.
cat >"$tmp/bin/sudo" <<'SH'
#!/bin/bash
echo "$*" >>"$XDG_CACHE_HOME/privileged"
SH
cat >"$tmp/bin/gh" <<'SH'
#!/bin/bash
exit 1
SH
cat >"$tmp/bin/curl" <<'SH'
#!/bin/bash
while [ "$#" -gt 1 ]; do
  if [ "$1" = -o ]; then printf 'forged' >"$2"; exit 0; fi
  shift
done
exit 1
SH
chmod +x "$tmp/bin/"{sudo,gh,curl}
for origin in download cache; do
  if [ "$origin" = cache ]; then
    cache=$XDG_CACHE_HOME/xscale/packages/hyprland-omarchy-0.57.2-12.18
    mkdir -p "$cache"
    printf 'forged' >"$cache/hyprland-0.57.2-12.18-$(uname -m).pkg.tar.zst"
  fi
  if "$root/bin/xscale" install --no-build >"$tmp/install.log" 2>&1 ||
    ! grep -q 'package digest mismatch' "$tmp/install.log" || [ -e "$XDG_CACHE_HOME/privileged" ]; then
    echo "FAIL $origin accepted a forged package"
    fail=1
  else
    echo "ok   $origin rejects a forged package before sudo"
  fi
done

# A valid proof for Arch cannot authorize an identically named Omarchy build.
export SYNC_hyprland=0.57.0-1 HAVE_hyprland=0.57.0-1 REPO_hyprland=omarchy PACKAGER_hyprland=Omarchy
hyprland no
cat >"$tmp/bin/gh" <<'SH'
#!/bin/bash
set -eu
[[ $1 == attestation && $2 == verify && $3 == *.pkg.tar.zst.proof ]]
proof=$3
grep -Fxq 'hyprland-omarchy-0.57.0-1.8' "$proof"
if [[ ${WRONG_SOURCE:-0} == 1 ]]; then
  hash=$(sed 's/^hyprland-omarchy-/hyprland-/' "$proof" | sha256sum)
else
  hash=$(sha256sum < "$proof")
fi
jq -n --arg name "${proof##*/}" --arg h "${hash%% *}" \
  '[{verificationResult:{statement:{subject:[{name:$name,digest:{sha256:$h}}]}}}]'
SH
if WRONG_SOURCE=1 "$root/bin/xscale" install --no-build >"$tmp/install.log" 2>&1 ||
  ! grep -q 'cannot authenticate hyprland-omarchy' "$tmp/install.log" || [ -e "$XDG_CACHE_HOME/privileged" ]; then
  cat "$tmp/install.log"
  echo "FAIL a proof from Arch must never authorize Omarchy's package"
  fail=1
else
  echo "ok   wrong recipe source rejected before privilege"
fi
if "$root/bin/xscale" install --no-build >"$tmp/install.log" 2>&1 &&
  grep -q 'pacman -U' "$XDG_CACHE_HOME/privileged"; then
  echo "ok   matching source proof accepted by the simulated installer"
else
  cat "$tmp/install.log"
  echo "FAIL matching source proof"
  fail=1
fi
rm -f "$XDG_CACHE_HOME/privileged"

# One bad download must not block the other package or reach pacman.
mkdir -p "$XDG_STATE_HOME/xscale"
touch "$XDG_STATE_HOME/xscale/packages"
# Without a prebuilt package the hook builds here; no recipe can be fetched
# in this test, so that build fails before makepkg and the package is pending.
mkdir -p "$tmp/offline"
printf '#!/bin/sh\nexit 1\n' >"$tmp/offline/git"
chmod +x "$tmp/offline/git"
HAVE_xorg_xwayland=26.1.0-1 SYNC_xorg_xwayland=26.1.0-1 PACKAGER_xorg_xwayland=Arch PATH="$tmp/offline:$PATH" \
  "$root/hooks/post-update.sh" >"$tmp/hook.log" 2>&1
if grep -q 'building xorg-xwayland here' "$tmp/hook.log" &&
  grep -q 'xorg-xwayland is pending' "$tmp/hook.log" &&
  ! grep -q 'building hyprland here' "$tmp/hook.log" &&
  grep -q 'pacman -U .*hyprland-0.57.0-1.8-' "$XDG_CACHE_HOME/privileged" &&
  ! grep -q 'pacman -U .*xorg-xwayland' "$XDG_CACHE_HOME/privileged"; then
  echo "ok   post-update repairs Hyprland independently of Xwayland"
else
  cat "$tmp/hook.log"
  echo "FAIL independent update repair"
  fail=1
fi
rm -f "$XDG_CACHE_HOME/privileged"

# A pinned version takes only its pinned commit: a remote with a matching
# version but different contents cannot substitute its own revision.
# The other cases use 0.57.99, a version Hyprland never released, so a pin
# the packages workflow adds for a real Omarchy rebuild cannot meet them.
export XSCALE_OMARCHY_PKGS=$tmp/remote SYNC_hyprland=0.57.2-18
fixture() { # fixture VERSION [EXTRA]: commit an Omarchy recipe at that version
  mkdir -p "$XSCALE_OMARCHY_PKGS/pkgbuilds/hyprland/.omarchy"
  printf 'pkgver=%s\npkgrel=%s\n%s' "${1%-*}" "${1##*-}" "${2:-}" >"$XSCALE_OMARCHY_PKGS/pkgbuilds/hyprland/PKGBUILD"
  date +%s%N >"$XSCALE_OMARCHY_PKGS/pkgbuilds/hyprland/.omarchy/package.json"
  git -C "$XSCALE_OMARCHY_PKGS" add pkgbuilds
  git -C "$XSCALE_OMARCHY_PKGS" -c user.name=fixture -c user.email=fixture@example.org commit -qm "fixture $1"
  git -C "$XSCALE_OMARCHY_PKGS" rev-parse HEAD
}
git init -q -b master "$XSCALE_OMARCHY_PKGS"
fixture 0.57.2-18 >/dev/null
if "$root/bin/xscale" recipe hyprland "$tmp/wrong" >"$tmp/recipe.log" 2>&1 || [ -e "$tmp/wrong/PKGBUILD" ]; then
  echo "FAIL substituted recipe"
  fail=1
else
  echo "ok   a matching version cannot substitute for a pinned commit"
fi
# A version no commit carries stops before makepkg.
export SYNC_hyprland=0.57.99-999
if "$root/bin/xscale" recipe hyprland "$tmp/unknown" >"$tmp/recipe.log" 2>&1 ||
  ! grep -q 'no unique reviewed recipe' "$tmp/recipe.log"; then
  echo "FAIL unknown recipe"
  fail=1
else
  echo "ok   unknown recipe rejected"
fi
# An unpinned version resolves to the newest commit carrying it when the
# commits differ only in Omarchy's metadata, as its rebuilds do.
fixture 0.57.99-30 >/dev/null
newest=$(fixture 0.57.99-30)
export SYNC_hyprland=0.57.99-30
if "$root/bin/xscale" recipe hyprland "$tmp/auto" >"$tmp/recipe.log" 2>&1 &&
  [ "$(cat "$tmp/auto/.xscale-recipe")" = "omarchy hyprland 0.57.99-30 $newest" ] &&
  [ ! -e "$tmp/auto/.omarchy" ]; then
  echo "ok   an unpinned Omarchy rebuild resolves to its recipe"
else
  cat "$tmp/recipe.log"
  echo "FAIL unpinned rebuild"
  fail=1
fi
# Two different recipes under one version are ambiguous.
fixture 0.57.99-31 >/dev/null
fixture 0.57.99-31 'source=(changed)' >/dev/null
export SYNC_hyprland=0.57.99-31
if "$root/bin/xscale" recipe hyprland "$tmp/ambiguous" >"$tmp/recipe.log" 2>&1 ||
  ! grep -q 'no unique reviewed recipe' "$tmp/recipe.log"; then
  echo "FAIL ambiguous recipe"
  fail=1
else
  echo "ok   two recipes under one version are rejected"
fi

# `xscale settings` on a Hyprland at 1.6 without xwayland:scale, under
# force_zero_scaling: X11 apps render at 1.6. GTK takes Xft/DPI as it is on
# top of a GDK_SCALE in the session, so with one its Xft/DPI is divided by it.
cat >"$tmp/bin/hyprctl" <<'SH'
#!/bin/bash
case "$1 $2 $3" in
  "monitors -j "*) echo '[{"scale":1.6},{"scale":1}]' ;;
  "getoption xwayland:force_zero_scaling "*) echo '{"bool":true}' ;;
  "getoption "*) echo 'no such option'; exit 1 ;;
esac
SH
printf '#!/bin/sh\nexit 0\n' >"$tmp/bin/xrdb"
cp "$tmp/bin/xrdb" "$tmp/bin/systemctl"
cp "$tmp/bin/xrdb" "$tmp/bin/dbus-update-activation-environment"
cp "$tmp/bin/xrdb" "$tmp/bin/xsettingsd"
# no themes to copy: settings are written without them
cp "$tmp/bin/xrdb" "$tmp/bin/gsettings"
chmod +x "$tmp/bin/hyprctl" "$tmp/bin/xrdb" "$tmp/bin/systemctl" "$tmp/bin/dbus-update-activation-environment" "$tmp/bin/xsettingsd" "$tmp/bin/gsettings"
settings_has() { # settings_has GDK_SCALE TEXT WHAT
  local scale=(-u GDK_SCALE)
  [ -z "$1" ] || scale=("GDK_SCALE=$1")
  if ! env -u XCURSOR_THEME "${scale[@]}" DISPLAY=:99 XDG_RUNTIME_DIR="$tmp" "$root/bin/xscale" settings >"$tmp/settings.log" 2>&1; then
    echo "FAIL xscale settings failed: $(cat "$tmp/settings.log")"
    fail=1
  elif grep -qxF -- "$2" "$XDG_CONFIG_HOME/xscale/xsettingsd.conf" 2>/dev/null; then
    echo "ok   $3"
  else
    echo "FAIL $3: no '$2' in: $(cat "$XDG_CONFIG_HOME/xscale/xsettingsd.conf" 2>/dev/null)"
    fail=1
  fi
}
settings_has "" "Xft/DPI 157696" "settings without GDK_SCALE give GTK the whole scale in Xft/DPI"
settings_has "" "Gdk/WindowScalingFactor 1" "settings without GDK_SCALE give GTK the whole part of 1.6"
settings_has 2 "Xft/DPI 78643" "settings under Omarchy's GDK_SCALE=2 divide Xft/DPI by it"
settings_has 2 "Gdk/WindowScalingFactor 2" "settings under GDK_SCALE=2 give GTK that scale"
if grep -qxF "Xft.dpi: 154" "$XDG_CONFIG_HOME/xscale/Xresources"; then
  echo "ok   the X resources keep the whole scale for toolkits without GDK_SCALE"
else
  echo "FAIL the X resources lost the whole scale"
  fail=1
fi
exit "$fail"
