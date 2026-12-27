# 3ds Max 2027 on Linux (Wine)

Autodesk 3ds Max 2027 (29.2.0.20588) runs on Linux under a patched Wine 11.0. Sign-in uses a normal Autodesk account. The Nitrous viewport renders through DXVK.

Claude was used to get through the Autodesk installer from start to end: launch, find out exactly why it stops, fix the cause (in Wine when Wine is at fault), repeat.
Licensing goes through the regular Autodesk sign-in.

Nothing here touches or bypasses Autodesk licensing.

![3ds Max 2027 with a teapot in the Nitrous viewport, Gentoo, GNOME 49 on Wayland, i5-10210U with UHD 620](docs/screenshot.png)

## Status

| # | Stage | State |
|---|-------|-------|
| 0 | Installer media verified (Authenticode, all Autodesk-signed) | ✅ |
| 1 | Prefix + runtimes (VC++ 2022, .NET 8/10, WebView2, DXVK) | ✅ |
| 2 | Autodesk Desktop Licensing service running | ✅ patch 0003 |
| 3 | `3dsMax.msi` installed, product 128S1 registered | ✅ |
| 4 | `3dsmax.exe` starts; product strings and UPI resolve | ✅ patch 0004 |
| 5 | Sign-in: Identity Manager → system browser → `adskidmgr://` handed back into Wine | ✅ |
| 6 | Main UI (Qt, WinForms, WPF) | ✅ |
| 7 | Nitrous viewport (D3D11 via DXVK), no white flashes | ✅ patch 0074 |
| 8 | Embedded WebView2 panels (license-type page, Identity Manager window) | ⚠️ blank or black; avoided, see Known issues |

Tested so far: creating and editing primitives, viewport navigation, UI panels. Startup takes about 30 s on an i5-10210U with UHD 620.

Skipped on purpose: the Material Library (MSIX/AdIX, ODIS error 4005), USD, Substance, and other optional plugins.

The full investigation log, with symptom, root cause and fix for each step, is in [docs/JOURNAL.md](docs/JOURNAL.md).

## Wine patches (`patches/wine-11.0/`, 74 files, one linear series on `wine-11.0`)

| Patch | Module | Fixes |
|-------|--------|-------|
| 0001 | ntdll | `<exe>.config` `<probing privatePath>`. ODIS `Setup.exe` couldn't load its assemblies. |
| 0002 | wintrust | `WTD_CHOICE_BLOB` + AppX P7X SIP. ODIS couldn't verify MSIX signatures. |
| 0003 | ntdll | Report `services.exe` as session 0. Go/.NET services (`svc.IsWindowsService`) otherwise run as console apps and the service start times out (1053). |
| 0004 | kernelbase | MUI satellite fallback (`<dir>\<lang>\<name>.mui`). Without it every language-neutral DLL returns empty strings, and 3ds Max fails at startup. |
| 0005–0070 | dcomp | Backport of wine-staging's DirectComposition series by Zhiyi Zhang (CodeWeavers). WebView2's GPU process needs `DCompositionCreateDevice`. |
| 0071–0072 | include | `dcomp.idl` / `d2d1effects.idl` from upstream master, needed by the backport. |
| 0073 | dxgi | staging's `CreateSwapChainForComposition` hack, used only by `msedgewebview2.exe`. |
| 0074 | server | Clip GL/Vulkan client areas of `WS_EX_TRANSPARENT` child windows out of the parent surface. The Nitrous viewport is such a window; white-initialised surface pixels were flushed over every frame, causing white flashes. |

Modules built from these and layered onto the private Wine tree are listed in [`scripts/patched-modules.txt`](scripts/patched-modules.txt):
`ntdll.so`, `ntdll.dll`, `wintrust.dll`, `kernelbase.dll`, `dcomp.dll`, `dxgi.dll`, `wineserver`.

## Reproducing

This assumes Gentoo with `app-emulation/wine-vanilla-11.0` (USE `wow64 vulkan opengl X wayland mingw`), a Vulkan driver (Mesa ANV here), and:

- build tools: `dev-vcs/git`, `sys-devel/flex`, `sys-devel/bison`, `dev-util/mingw64-toolchain` (USE=mingw pulls the last three in to build wine-vanilla, but `emerge --depclean` removes them again)
- `app-emulation/winetricks`, `net-misc/curl`, `x11-misc/xdg-utils`, python 3
- the 3ds Max 2027 installer media unpacked to `~/3dsmax-setup` (or set `MAXSRC`)

The repo can be cloned anywhere; the scripts find it from their own location. The prefix is `~/.wine-3dsmax`, the private Wine tree goes to `~/opt/wine-11.0-patched`, and the Wine source to `~/src/wine-11.0` (or set `WINESRC`).

```sh
scripts/make-wine-tree.sh            # private copy of wine-vanilla-11.0 in ~/opt, system wine untouched
scripts/build-wine.sh                # apply patches/wine-11.0, build + deploy the patched modules
make -C tools                        # sigcheck.exe, winlist.exe, muitest.exe
scripts/setup-prefix.sh              # prefix, VC++, .NET 8/10, WebView2, DXVK
scripts/install-licensing.sh         # expect "STATE : 4 RUNNING"
scripts/install-max-msi.sh           # core 3dsMax.msi without ODIS
scripts/install-identity-manager.sh  # ODIS + Identity Manager 1.12.0.7 from Autodesk's CDN + adskidmgr:// handler
scripts/set-named-user.sh            # named-user licensing (skips the WebView2 license-type page)
scripts/setup-webview2.sh            # WebView2 flags + per-app d3d overrides
scripts/install-launcher.sh          # one "3ds Max 2027" launcher with icon and .max file type, removes the installer's shortcuts
```

Then start **3ds Max 2027** from the app grid, or run `scripts/run-3dsmax.sh [file.max]`. On first launch Identity Manager opens the Autodesk sign-in page in your browser. After you log in, the browser offers to open an `adskidmgr://` link; allow it. Logs are written to `logs/`.

## Nix flake

The flake builds the same patched Wine 12.0-rc1 package used for 3ds Max 2026 on NixOS, together with a DXVK 3.x build patched for the wireframe stream-output regression. It applies `patches/wine-11.0/*.patch` (skipping five patches already upstream or requiring 11.0 context), then the Wine 12.0 fixes in `patches/wine-12.0/`, and `patches/dxvk/dxvk-xfb-entries.patch` to DXVK.

```sh
nix build .                       # wine-3dsmax (also .#wine-3dsmax)
nix build .#dxvk-wine-3dsmax      # patched DXVK alone
nix build .#wine-3dsmax-portable  # self-contained .tar.gz for machines without Nix
nix flake check                   # Python tooling unit tests
nix shell .#wine-3dsmax.patchedWine  # wine / winepath with original names
```

`nix/package.nix` and `nix/dxvk.nix` hold the package expressions; `nix/` also carries the Nix-specific wrapper and helper scripts installed alongside this repo's `scripts/`. `wine-3dsmax-portable` uses [nix-tarball-bundler](https://codeberg.org/mariebnl/nix-tarball-bundler) to package the full closure and a static launcher plus `nix-user-chroot` into a relocatable `.tar.gz`.

## GitHub Actions

`.github/workflows/build.yml` runs on `v*` tags only: it builds the portable `wine-3dsmax` tarball and runs `nix flake check` on `ubuntu-latest` (caching builds via Magic Nix Cache), then publishes `wine-3dsmax-<tag>-x86_64-linux.tar.gz` plus a `.sha256` checksum as a GitHub Release.

To use a Release tarball (no Nix installation needed):

```sh
sha256sum -c wine-3dsmax-<tag>-x86_64-linux.tar.gz.sha256
mkdir wine-3dsmax
tar -xzf wine-3dsmax-<tag>-x86_64-linux.tar.gz -C wine-3dsmax
./wine-3dsmax/wine-3dsmax
```

The archive carries its own Nix store closure, a static launcher and `nix-user-chroot`; the
launcher mounts that store on `/nix` inside an unprivileged user namespace and does not touch the
host's `/nix/store`. Unprivileged user namespaces with bind mounts must be allowed; `unshare --user
--pid echo YES` alone does not prove this. Check with:

```sh
unshare --user --map-root-user --mount sh -c 'd=$(mktemp -d); mount --bind "$d" "$d" && umount "$d"'
```

This works by default on NixOS. Ubuntu 24.04 and later may restrict it with AppArmor; either
provide an AppArmor profile that allows user namespaces, or relax the restriction:

```sh
sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0
```

The bundle exposes only the main `wine-3dsmax` entry point.

If the host root has top-level symlinks into a host `/nix/store` path that is not in the bundle
(some containers have `/init`), `nix-user-chroot` aborts while mirroring `/`. Exclude such paths
before launching:

```sh
cd wine-3dsmax
mkdir -p nix/etc/nix-user-chroot
printf '[excludes]\npaths = [ "/init" ]\n' > nix/etc/nix-user-chroot/path-config.toml
./wine-3dsmax
```

The tarball contains only the patched Wine + scripts, not 3ds Max or Autodesk licensing. On non-NixOS
hosts, GPU drivers (OpenGL/Vulkan) are taken from the host; if the bundled Vulkan loader cannot find
them, link the host driver libraries into `nix/var/nix/opengl-driver/lib` inside the extracted directory
(`nix-user-chroot` binds that to `/run/opengl-driver/lib` inside the namespace).

## Layout

```
flake.nix / flake.lock           Nix flake for the patched Wine 12.0 package
nix/                             Nix package expressions, wrapper and helper scripts
docs/JOURNAL.md                 hill-climb log
patches/wine-11.0/              wine patch series (git format-patch, for wine-11.0)
patches/wine-12.0/              wine-12.0 patches layered on top of the above
patches/staging-dcomp/          the original wine-staging dcomp series, for reference
patches/dxvk/                   DXVK stream-output patch for 3ds Max wireframe view
scripts/                        setup, build, deploy, launch (see above)
.github/workflows/build.yml     CI build + Release tarball
tools/sigcheck.c                WinVerifyTrust signature checker
tools/winlist.c                 window tree with X11 ids, plus click/show/hide/redraw/class (debugging aid)
tools/muitest.c                 LoadString test for MUI fallback
logs/ snapshots/ downloads/ extract/   local only (gitignored)
```

## Known issues

- **Embedded WebView2 renders blank or black.** The browser processes draw into child windows whose top-level belongs to another process (the Autodesk host app). Wine 11 can't composite cross-process child windows: GDI and offscreen GL/Vulkan blits get overwritten by the owner's surface. Login avoids WebView2 entirely by using the system browser. Proper fix: cross-process client surfaces in win32u/winex11 (not done).
- **GNOME "is not responding" dialogs.** Mutter pings windows. If 3ds Max's main thread is busy, as in long loads, nobody answers. Raising the timeout helps: `gsettings set org.gnome.mutter check-alive-timeout 30000`.
- **First launch "Privacy Settings" dialog kills 3ds Max** (exit 244) when submitted, and the answer is never saved, so it keeps coming back. Run `scripts/set-privacy-consent.sh` after signing in once; it records the preferences (default: optional data collection off).
- **GNOME title bar too tall?** `scripts/desktop/install-slim-titlebars.sh` slims title bars of X11 windows (all of them, not just 3ds Max) via `~/.config/gtk-4.0/gtk.css`. Wine's own caption (`Decorated=N`) was tried and looks like Windows 95.
- **Never launch through the system `wine`.** The installer's own shortcuts use the unpatched system Wine. `install-launcher.sh` removes them, and `env.sh` disables winemenubuilder so they don't come back.
- `RegisterInventorServerHost` (Inventor import) wasn't registered by the MSI under Wine. To fix it by hand, run `MaxInventorServerHost.exe /regserver`.
- Edge Selection is not visible (Editable Poly)

## Installer workarounds

- **The build dir must use Gentoo's install paths.** `ntdll.so` bakes in `DATADIR`; with `/usr/local` it can't load `l_intl.nls` and segfaults in `ntdll_towupper`.
- **`Current?` directories are normal.** Wine 11 stores junctions as `name?` plus the `user.WINEREPARSE` xattr.
- **msiexec quoting.** Wine turns `"PROP=C:\a b"` into `"PROP="C:\a b""` (exit 1639), so the MSI is run from a `.bat`.
- **DLL overrides.** `*name` keys beat plain `name` keys, so per-app overrides must also use the `*` form.

## License

Scripts, tools and docs: [MIT](LICENSE). The Wine patches in `patches/` modify Wine and stay under Wine's license, LGPL-2.1-or-later; the dcomp series keeps its original authors.
