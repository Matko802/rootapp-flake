# rootapp-flake

Root messaging platform packaged from the official upstream AppImage.

- Upstream: https://www.rootapp.com
- Download page: https://www.rootapp.com/download
- Upstream AppImage: `https://installer.rootapp.com/installer/Linux/X64/Root.AppImage`
- Pinned build: `sources.nix` (`version`, immutable `url`, `hash`)
- Binary: `rootapp`
- Platform: `x86_64-linux`

## Try it

```bash
NIXPKGS_ALLOW_UNFREE=1 nix run --impure github:Matko802/rootapp-flake
```

> Note: Root is proprietary, so the package is marked `unfree`.
> You need `allowUnfree`, e.g. `NIXPKGS_ALLOW_UNFREE=1 ... --impure`
> for one-off runs, or `nixpkgs.config.allowUnfree = true;` in your
> NixOS config.

## Use in your NixOS flake

```nix
rootapp = {
  url = "github:Matko802/rootapp-flake";
  inputs.nixpkgs.follows = "nixpkgs";
};
```

```nix
nixpkgs.overlays = [ inputs.rootapp.overlays.default ];
```

```nix
users.users.you.packages = with pkgs; [
  rootapp
];
```

## Update to a newer AppImage

`sources.nix` is the only file that needs to change between releases.

```bash
./update.sh
# or
nix run .#update
```

The script reads the upstream release manifest, downloads the latest AppImage
only when the version changed (or when the current URL still points at the
mutable upstream URL), verifies the version embedded in the AppImage, computes
the hash, and rewrites `sources.nix`. With `GH_TOKEN` set it also uploads the
build to the `mirror` release and pins that immutable URL.

Add `--check` to exit non-zero when `sources.nix` is stale without downloading
the AppImage, or `--no-mirror` to pin the mutable upstream URL.

## Automatic updates

The `Update Root AppImage` GitHub Actions workflow
(`.github/workflows/update.yml`) runs daily at 06:00 UTC and can also be
triggered manually from the Actions tab or by changing `scripts/update.sh`.

When `sources.nix` is stale — a new version appeared, or the current build
still points at the mutable upstream URL — it:

1. downloads the upstream AppImage,
2. uploads it to the repository's `mirror` release under a versioned,
   never-overwritten asset name,
3. rewrites `sources.nix` to point at that immutable URL and hash,
4. verifies the package builds, and
5. commits `sources.nix` to `main`.

Mirroring is what keeps old locks working: upstream replaces `Root.AppImage`
in place, so a pinned hash would break as soon as Root ships a new build.
Each mirrored asset has a unique name and is never replaced.

## Troubleshooting

### Embedded sites are unresponsive or keep reloading

WebKitGTK creates an audio sink as soon as a page contains a media element.
If its default `autoaudiosink` is unavailable, `WebKitWebProcess` aborts in
`createAudioSink()` and the embedded site reloads in a crash loop. This
typically shows up as repeated `WebKitWebProcess` core dumps:

```bash
journalctl --user -n 50 --no-pager | grep -i WebKitWebProcess
```

The package includes the GStreamer plugin set (`gst-plugins-good`,
`gst-plugins-bad`, `gst-plugins-ugly`, and `gst-libav`) so `autoaudiosink`
and the common audio/video codecs are available to WebKitGTK.

### Login screen / Turnstile does not load

Root shows the login view with Avalonia, but the Cloudflare Turnstile
challenge runs in an embedded WebKitGTK view. WebKitGTK uses GIO for
networking, so it needs `glib-networking` to provide TLS. Without it the
web view cannot open `https://challenges.cloudflare.com`, the login button
appears to do nothing, and Root may fall back to the system browser.

The package includes `glib-networking` and puts its modules on
`GIO_EXTRA_MODULES` in the wrapper, so this works out of the box on Nix.
You can confirm the wrapper sets it with:

```bash
grep GIO_EXTRA_MODULES "$(readlink -f "$(command -v rootapp)")"
```

If login still fails, run the app from a terminal and check its output. Root
uses the system browser as a fallback when the embedded challenge is
unavailable.

### No notification sound with native notifications enabled

Root's notification sound is played only by its own notification UI. When
"Native notifications" is enabled in Root's Notification settings, Root sends
the notification through `org.freedesktop.Notifications.Notify` instead and
neither plays its built-in sound nor includes a `sound-name`/`sound-file` D-Bus
hint. The system notification daemon is then solely responsible for sound; for
example, a minimal Quickshell notification server without custom sound playback
shows the notification silently.

To get Root's built-in notification sound, disable "Native notifications" and
keep "Notification sounds" enabled in Root's Notification settings. Incoming
call ringtones use a separate Root audio path and still play regardless of the
notification style.

### File picker / banner upload does nothing

Root uses the XDG desktop portal for file dialogs. On some non-GNOME
desktops (for example niri) the default portal configuration picks the
GNOME backend, which may not provide `FileChooser`. Check with:

```bash
journalctl --user -u xdg-desktop-portal -n 20 --no-pager
```

If you see `org.freedesktop.impl.portal.FileChooser` not being available,
pin the GTK backend. On NixOS, declare it in your system configuration:

```nix
xdg.portal.config.niri = {
  default = [ "gnome" "gtk" ];
  "org.freedesktop.impl.portal.Access" = [ "gtk" ];
  "org.freedesktop.impl.portal.FileChooser" = [ "gtk" ];
  "org.freedesktop.impl.portal.Notification" = [ "gtk" ];
  "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
};
```

Without NixOS, create `~/.config/xdg-desktop-portal/portals.conf`
with the same keys in `[preferred]` form:

```ini
[preferred]
default=gnome;gtk;
org.freedesktop.impl.portal.Access=gtk;
org.freedesktop.impl.portal.FileChooser=gtk;
org.freedesktop.impl.portal.Notification=gtk;
org.freedesktop.impl.portal.Secret=gnome-keyring;
```

then restart the portal:

```bash
systemctl --user restart xdg-desktop-portal.service
```

The package provides Root's runtime libraries: WebKitGTK 4.1,
GLib-Networking, the GStreamer plugin set, LibVLC with its FFmpeg and
PulseAudio plugins, libinput, and libva. GLib-Networking supplies the TLS
backend that WebKitGTK/GIO needs for HTTPS, GStreamer supplies the media
pipeline and audio sinks WebKitGTK requires, and LibVLC provides media
playback. The desktop entry and icon follow the dependency-complete AUR
`rootapp-bin` package layout.

Remaining optional dependencies from AUR `rootapp-bin` are host-level
services or hardware-specific drivers, so configure them on NixOS as usual:
XDG desktop portals (see above), PipeWire/WirePlumber/pipewire-pulse,
a notification daemon, a StatusNotifierItem tray host, IBus/Fcitx5, and your
VA-API/Vulkan GPU drivers.
