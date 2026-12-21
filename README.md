# xscale

Keep X11 windows sharp and the right size as you move them between displays.

[Watch the 34-second comparison in 1440p](https://github.com/ParkerrDev/xscale/releases/latest/download/xscale.mp4)

[![The same X11 window moves between two displays with stock scaling and with xscale](assets/preview.webp)](https://github.com/ParkerrDev/xscale/releases/latest/download/xscale.mp4)

```bash
omarchy plugin add https://github.com/ParkerrDev/xscale --enable
```

Right-click the tray button to check display scales and X11 status immediately. Left-click to review the package changes needed for sharp scaling. Enabling the widget leaves system packages alone.

> For Omarchy with Hyprland 0.56 or 0.57. The plugin needs Omarchy 4.5 or newer; on older Omarchy, install [by hand](#by-hand). Setup supports Lua and the Hyprlang configuration used on Omarchy 3.8.5 stable. It asks before changing anything, then asks for sudo to install the patched packages. Log out and back in to use them.
> `xscale uninstall` puts Arch's back and takes the rest away.

<details>
<summary><b>Compare X11 scaling</b></summary>

| X11 apps | On a monitor at 1.6 | On a monitor at 1 |
|---|---|---|
| Omarchy as it ships | small: drawn at 1, shown pixel for pixel | right |
| Hyprland as it ships | blurry: drawn at 1, enlarged | right |
| Omarchy and a scale set per app | sharp, sized by hand for this monitor | too big: the same pixels |
| **xscale** | **sharp, the size of the Wayland app** | **sharp, the size of the Wayland app** |

</details>

<details>
<summary><b>How it works</b></summary>

X11 gives its clients a single coordinate space and DPI. Hyprland normally enlarges an app drawn at 1×, which blurs it. Omarchy uses `force_zero_scaling`, so the app stays sharp but can look tiny. Per-app overrides such as `GDK_SCALE`, `Xft.dpi`, `--ozone-platform` and `STEAM_FORCE_DESKTOPUI_SCALING` fit only one monitor at a time.

xscale renders at the highest display scale, rounding up by default. Hyprland then draws the window at its logical size on each output, downsampling where needed.

### Three parts

1. **The protocol.** `xwayland_shell_v1` version 2 gains one event, `scale`, in which the compositor tells Xwayland the scale its X11 clients render at (times 120, as `wp_fractional_scale_v1` has it). [protocol/xwayland-shell-v1.xml](protocol/xwayland-shell-v1.xml)
2. **Xwayland** ([patches/xwayland-rootless-scale.patch](patches/xwayland-rootless-scale.patch) up to 24.1, [patches/xwayland-rootless-scale-26.1.patch](patches/xwayland-rootless-scale-26.1.patch) from 26.1), rootless, with that scale: lays the X11 screen out at the outputs' logical geometry times the scale, shows every surface at its buffer size divided by it (`wp_viewport`, so any window size and any fractional scale work), maps pointer, touch and tablet coordinates back, shows X11 cursors at their size divided by it, and passes XTest input to libei at logical coordinates. Without the event, or with a compositor that only knows version 1, nothing changes.
3. **Hyprland** ([patches/hyprland-xwayland-scale.patch](patches/hyprland-xwayland-scale.patch) up to 0.56, [patches/hyprland-xwayland-scale-0.57.0.patch](patches/hyprland-xwayland-scale-0.57.0.patch) from 0.57.0): the option `xwayland:scale`, the one scale every X11 client renders at. Up to 0.56, with an Xwayland that binds version 2 it sends the scale and treats X11 surfaces like any other, and with a stock Xwayland it scales the X11 windows itself. From 0.57.0, which moved X11 windows into a class of their own, the package carries the patch offered to Omarchy, which always scales them itself, with any Xwayland. Either way an X11 cursor is never shown smaller than Hyprland's own: GTK and Qt draw theirs at `XCURSOR_SIZE` times the scale, while Chromium and Electron apps, Steam and Wine draw `XCURSOR_SIZE` as it is, and both come out the size of Hyprland's cursor. It also fixes X11 size hints (minimum and maximum sizes), which Hyprland before 0.57.0 took as logical sizes while they are X11 pixels, and adds the window rule `xwayland_unscaled` for apps that draw at 1x whatever they are told.

Changing either `xwayland:scale` or `xwayland:force_zero_scaling` refreshes the cached X11 scale on reload, even when monitor rules are unchanged.

### The toolkits

No toolkit needs a patch. At every login `xscale settings` tells X11 toolkits the scale through the X resources (`Xft.dpi`, `Xcursor.size`) and XSETTINGS (GTK's scale, font, icon and cursor theme, copied from the Wayland side), and Steam through its own variable, which reaches the whole session through uwsm. Omarchy's own `GDK_SCALE` is left out of the session while xscale's Hyprland runs ([hypr/xscale-early.lua](hypr/xscale-early.lua), loaded before Omarchy's defaults): on top of those settings GTK and Steam would count the scale twice and come out at twice their size. A `GDK_SCALE` you set yourself in `~/.config/hypr` still applies, and so does Omarchy's while a Hyprland without `xwayland:scale` runs: either way GTK is given that scale and a DPI divided by it, so its text comes out at the X11 scale and not at both multiplied.

### The packages

`xscale recipe` fetches Arch's own recipe for the version Arch has, from Arch's packaging repository, and lays xscale's patch over it (`pkg/`): the patch goes on after Arch's `prepare()`, and the release number becomes Arch's plus `.N`. An Omarchy hotfix release that has a dot already, such as `12.1`, gets the digits after it instead (`12.18`), since makepkg takes one dot at most. Nothing else of Arch's recipe changes, the sources' checksums and Xwayland's signature are checked as Arch checks them, and pacman gives Arch's package back at Arch's next release.

Omarchy builds its own Hyprland on some channels, from its own recipe with patches of its own (boot splash hold, pointer and monitor fixes), in its `[omarchy]` repository ahead of Arch's. Where pacman takes Hyprland from there, `xscale recipe` starts from Omarchy's recipe instead: the one in [omacom/omarchy-pkgs](https://github.com/omacom/omarchy-pkgs) at the commit that made that version, with the same patch on after Omarchy's. An Omarchy Hyprland that carries `xwayland:scale` itself needs nothing from xscale and is kept as it is.

The [packages workflow](.github/workflows/packages.yml) checks Arch and Omarchy stable, rc and edge every hour. Local and hosted builds fetch the full commit listed for the repository, package and version in [recipes.lock](pkg/recipes.lock), and check the commit and package version before running makepkg. A pinned version accepts no other commit. Omarchy rebuilds its Hyprland every few days, so a version without a pin is resolved instead: Arch's release tag for it, or the newest commit on Omarchy's `omarchy-pkgs` master that carries it. Those are the commits Arch's and Omarchy's own packages are built from. If two of Omarchy's commits hold different recipes under one version, or none carries it, or it is a dotted hotfix, the build stops until a pin is added. After a release, the workflow commits its recipe and package digest to the lock files.

Before installation, xscale copies each downloaded or cached package into a private directory and verifies it against [packages.lock](pkg/packages.lock). For releases newer than that file, it requires an authenticated GitHub CLI (`github-cli`) and verifies a proof signed by this repository's packages workflow on master. The proof covers the release tag, filename and SHA-256 digest. The tag distinguishes an Omarchy build from an Arch build with the same filename. Older unpinned downloads without this proof need a reviewed pin. If verification fails, installation stops. The release's SHA256SUMS is provided for manual checks. Local builds use separate output directories.

</details>

<details>
<summary><b>Installation</b></summary>

### As an Omarchy plugin

```bash
omarchy plugin add https://github.com/ParkerrDev/xscale --enable
```

or **Setup › Plugins › Add** with that address. It clones xscale into `~/.config/omarchy/plugins/io.github.parkerrdev.xscale` and puts its button in the bar. Adding it changes nothing else. The button's state:

| Button | Means | A click |
|---|---|---|
| dimmed | not set up yet | explains setup in a terminal and runs it after a yes |
| urgent | an update replaced xscale's packages or configuration | the same setup again |
| dimmed, after setup | xscale's Hyprland is installed but not running yet | its status; log out and back in |
| plain | X11 apps render at the highest scale and show at their logical size | its status |

If xscale is already set up from another clone, the button uses that one and never repoints it. `omarchy plugin update` brings the plugin's copy up to date.

Setup:

1. links the command, Lua modules, post-update hook and Steam's session variable into your home folder, then adds marked blocks to the existing Hyprland config (one at the end, and one before Omarchy's defaults);
2. runs `xscale install`: downloads xscale's Hyprland and Xwayland, authenticates them as described above, and installs them and `xsettingsd` with `sudo pacman`.

Log out and back in, and X11 apps are drawn at their monitors' scale.

### By hand

```bash
git clone https://github.com/ParkerrDev/xscale ~/.local/share/xscale
~/.local/share/xscale/install.sh --no-packages   # the links only
xscale install                                   # the packages, when you are ready
```

### Updates

The daily checks install and remove xscale against the current `dev`, `master` and default branch of `omacom/omarchy`. They exercise each branch's session config and post-update hook. Omarchy's `dev` and `quattro` use Lua. The Omarchy 3.8.5 `master` template uses Hyprlang, which works with Hyprland 0.56. If your channel offers Hyprland 0.57, migrate to a Lua config before setting up xscale. Hyprland 0.57 ignores `hyprland.conf`.

When Arch or Omarchy releases a new Hyprland or Xwayland, `omarchy update` installs theirs in place of xscale's. The post-update hook restores each verified package independently using the update’s existing authorization. A missing Xwayland release leaves Hyprland free to update before compositor plugins rebuild. The next update retries outstanding packages. If Hyprland has only its three emergency bindings and the scale option is unset, the hook asks it to reread the Lua configuration once. This leaves loaded plugins in place. If the new release came out too recently to be prebuilt, the hook builds it here and keeps the update's sudo open until it is installed. If sudo has already closed, or the build fails, it says to run `xscale install`.

Hyprland plugins are built against the installed Hyprland's headers (hyprpm does that), and xscale's Hyprland installs its headers like Arch's.

### Uninstall

```bash
xscale uninstall
omarchy plugin remove io.github.parkerrdev.xscale   # if it was added as a plugin
```

It restores the repository packages and removes xscale's links, marked configuration blocks and generated settings. Remove the plugin after `xscale uninstall`: with the plugin's copy gone first, the links point nowhere and `xscale uninstall` is gone with them.

### Requirements

Omarchy (Arch) with Hyprland 0.56 or 0.57, `git`, `jq`, `pacman` and `sudo`. Setup installs `xsettingsd` from Arch's repositories. Building a package here, only for a release out in the last few hours, needs `base-devel`.

</details>

<details>
<summary><b>Commands</b></summary>

```
xscale status              what is installed, and what the running session does
xscale install             xscale's Hyprland and Xwayland in place of Arch's (sudo pacman -U)
          --no-build       only a prebuilt package; never build here
          --noconfirm      ask pacman nothing
xscale check               the packages that do not scale X11 apps as installed
xscale restore             the repositories' own Hyprland and Xwayland back
xscale uninstall           restore, then take everything else away
xscale settings            tell X11 toolkits the scale (run at every login)
xscale build               build both packages here, install nothing
xscale recipe NAME DIR     Arch's (or Omarchy's) recipe for NAME with xscale's patch, in DIR
```

</details>

<details>
<summary><b>Configuration</b></summary>

The scale is `scale` in `hypr/xscale.lua`, or `xwayland:scale` in `hypr/xscale.conf` for Hyprlang sessions.

| `scale` | X11 apps render at | |
|---|---|---|
| `-1` (default) | the highest monitor scale, rounded up | suits every toolkit, because GTK only scales by whole numbers |
| `-2` | the highest monitor scale as it is | pixel for pixel on that monitor, but GTK apps then scale only their text |
| a number | that number | |

Some X11 apps draw at 1x whatever they are told (Steam's updater, old Xlib and SDL programs), and so come out at a fraction of their size. The window rule `xwayland_unscaled` shows such a window at its X11 size instead, its pixels enlarged, as a HiDPI desktop shows an app that was never made for it; its menus and tooltips follow, and the pointer lands on the X11 pixel it is over. `hypr/xscale.lua` gives the rule to Steam's updater, and **Super+Alt+X** gives it to the focused window, or takes it away. `xwayland:unscaled_windows = false` turns the rule off everywhere.

</details>

<details>
<summary><b>Results</b></summary>

The original 0.56 measurements used a nested Hyprland with a monitor at 1.6 and a second at 1, with `tools/xprobe.c`, an X11 window for measuring sharpness, the pointer and the cursor:

- X11 at `-2` (1.6) on the 1.6 monitor: a one-pixel checkerboard comes out exactly, 0 grey pixels out of 1.39 million.
- X11 at `-1` (2), the default: an X11 window on the monitor at 1 is filtered down cleanly, with no rows dropped, and GTK 3 (zenity, Bambu Studio) and Qt 6 windows are the same size as the same apps on Wayland, on both monitors.
- The pointer lands on the X11 pixel it is over, on either monitor, and the X11 cursor is the size of Hyprland's own, both for an app that draws it at the scale (GTK, Qt) and for one that draws it at `XCURSOR_SIZE` as it is (Steam, Chromium, Wine), with either Xwayland.
- A 300x200 X11 window drawing at 1x, ruled `xwayland_unscaled`, is 300x200 logical pixels instead of 150x100; a popup it opens 20,30 X11 pixels inside it sits 20,30 logical pixels inside it. Switching the rule keeps the window's X11 size, so the app never sees a resize.
- Hyprland's 275 unit tests pass, 5 of them new for this. A stock Hyprland with xscale's Xwayland, and xscale's Hyprland with a stock Xwayland, both behave as before.

On 0.57.1, all four Omarchy package patches apply without fuzz and the full x86_64 compositor builds with hyprutils 0.14.3 and Aquamarine 0.16.0. Fresh nested runtime checks with stock Xwayland confirm:

- An 800x600 X11 window at scale 2 stays 400x300 logical pixels when moved between monitors at 1.6 and 1; its X11 buffer remains 800x600.
- Toggling `xwayland_unscaled` changes that window to 800x600 logical pixels and back. Its already-open 200x100 menu also changes from 100x50 to 200x100 and back, preserving its 40,60 X11-pixel offset as 20,30 or 40,60 logical pixels respectively.
- Pointer motion to 300,250 logical pixels reaches 600,500 in X11. Setting `xwayland.unscaled_windows = false` and reloading disables the rule for both the window and its open menu.

These 0.57.1 checks cover geometry, input and live rule changes; the checkerboard and cursor pixel measurements above are from 0.56.

</details>

<details>
<summary><b>Upstream</b></summary>

The change is written to go into wayland-protocols, Xwayland and Hyprland, so that one day none of this is needed. [upstream/](upstream/README.md) has each part rebased on its project's main branch and built there, with the text of each merge request. None has been submitted yet. The Hyprland half, without the protocol part, is proposed for Omarchy's own Hyprland in [omacom/omarchy-pkgs#1757](https://github.com/omacom/omarchy-pkgs/pull/1757).

</details>

<details>
<summary><b>Limits</b></summary>

- **One scale for all X11 apps.** That is X11's own limit. On monitors below the highest scale, X11 windows are downscaled from it: sharp, at some extra GPU work.
- **Arch's releases.** When a new Hyprland or Xwayland changes the code a patch touches, the patch has to be refreshed before that release can be built. The checks workflow tries both patches on Arch's recipes every day, so it shows first here. Until then Arch's packages stay, and X11 apps are scaled the old way.
- **x86_64.** The prebuilt packages are for x86_64; elsewhere `xscale install` builds them.

</details>

<details>
<summary><b>Files</b></summary>

```
bin/xscale            status, check, install, restore, uninstall, settings, build, recipe
hypr/xscale.lua       xwayland:scale, the toolkit settings at login, unscaled apps
hooks/post-update.sh  xscale's packages back after an update brought Arch's
session/uwsm-env      Steam's scale for the whole session
patches/              the Hyprland and Xwayland patches
pkg/                  the overlay laid over the recipes; Omarchy's key and channel setup for CI
protocol/             xwayland-shell-v1.xml, version 2
tools/xprobe.c        an X11 window for measuring sharpness, pointer and cursor
upstream/             the change as each project takes it
```

</details>

<details>
<summary><b>License</b></summary>

MIT, see [LICENSE](LICENSE). The patches are offered to each project under its own license: Hyprland's BSD 3-Clause, and the MIT-style licenses of the X server and wayland-protocols. The recipes the packages are built from are Arch Linux's (0BSD).

</details>
