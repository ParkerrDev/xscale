# >>> xscale: Xwayland with the rootless scale of xwayland_shell_v1 version 2.
# Up to 24.1, patches/xwayland-rootless-scale.patch. From 26.1, which renamed
# the output geometry to logical_*, patches/xwayland-rootless-scale-26.1.patch.
# Raise the release for the patch that changed, so the change is built and
# installed as a new release.
_xscale_patches="xwayland-rootless-scale.patch xwayland-rootless-scale-26.1.patch"
if [ "$(vercmp "$pkgver" 26.1.0)" -lt 0 ]; then
  _xscale_release=1
  _xscale_patch=xwayland-rootless-scale.patch
else
  _xscale_release=1
  _xscale_patch=xwayland-rootless-scale-26.1.patch
fi
_xscale_dir="xwayland-$pkgver"
