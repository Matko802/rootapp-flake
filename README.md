# rootapp-flake

Root messaging platform packaged from the official upstream AppImage.

- Upstream: https://www.rootapp.com
- Download page: https://www.rootapp.com/download
- AppImage: `https://installer.rootapp.com/installer/Linux/X64/Root.AppImage`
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

```bash
./update.sh
```

The script fetches the latest AppImage from the official download URL,
prefetches the new hash, reads the version from the embedded
`Root.desktop`, and rewrites `version` and `hash` in `package.nix`.

## Automatic updates

A GitHub Actions workflow (`.github/workflows/update.yml`) checks the
official AppImage daily and can also be triggered manually from the
Actions tab. When the upstream version changes it runs `update.sh`,
verifies the package builds, and commits the updated `package.nix` to
`main`.

## Troubleshooting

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

WebKitGTK 4.1 is provided by the package so the embedded web views
(video player, some profile/community screens) work out of the box.
