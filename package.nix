{
  appimageTools,
  fetchurl,
  glib-networking,
  gst_all_1,
  lib,
  libinput,
  libva,
  libvlc,
  makeWrapper,
  symlinkJoin,
  webkitgtk_4_1,
  sources ? import ./sources.nix,
}:

let
  pname = "rootapp";
  inherit (sources) version;

  src = fetchurl {
    inherit (sources) url hash;
    name = "Root-${version}.AppImage";
  };

  appimageContents = appimageTools.extract {
    inherit pname version src;
  };

  app = appimageTools.wrapType2 {
    inherit pname version src;

    extraPkgs = _: [
      webkitgtk_4_1
      gst_all_1.gst-plugins-good
      gst_all_1.gst-plugins-bad
      gst_all_1.gst-plugins-ugly
      gst_all_1.gst-libav
      libvlc
      libinput
      libva
    ];

    extraInstallCommands = ''
      install -Dm644 /dev/stdin $out/share/applications/rootapp-app.desktop <<EOF
      [Desktop Entry]
      Type=Application
      Name=Root
      Comment=Root App is a new Discord alternative, designed for gaming communities and large online groups
      Exec=rootapp %U
      Icon=rootapp
      Terminal=false
      StartupWMClass=Root
      Categories=Network;InstantMessaging;
      MimeType=x-scheme-handler/rootapp;
      EOF

      install -Dm644 ${appimageContents}/Root.png $out/share/icons/hicolor/512x512/apps/rootapp.png
      install -Dm644 ${appimageContents}/Root.png $out/share/pixmaps/rootapp.png
    '';

    meta = {
      description = "Root App is a new Discord alternative, designed for gaming communities and large online groups";
      longDescription = ''
        Voice, video, and chat plus powerful apps for communities. Packaged
        from the official Linux AppImage so it runs on NixOS and other Nix
        setups. GLib-Networking is added to GIO so the embedded WebKitGTK
        views (login and Cloudflare Turnstile) can make TLS connections, the
        GStreamer plugin set is included so WebKitGTK media elements do not
        crash the web process, and LibVLC, libinput, and libva match the
        runtime libraries Root expects on Linux.
      '';
      homepage = "https://www.rootapp.com";
      downloadPage = "https://www.rootapp.com/download";
      license = lib.licenses.unfree;
      platforms = [ "x86_64-linux" ];
      sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
      mainProgram = "rootapp";
      maintainers = [ ];
    };
  };
in
symlinkJoin {
  name = "${pname}-${version}";

  paths = [ app ];

  nativeBuildInputs = [ makeWrapper ];

  postBuild = ''
    wrapProgram $out/bin/rootapp \
      --prefix GIO_EXTRA_MODULES : ${glib-networking}/lib/gio/modules
  '';

  meta = app.meta;
}
