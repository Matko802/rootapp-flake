{
  appimageTools,
  fetchurl,
  glib-networking,
  gst_all_1,
  lib,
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
    ];

    extraInstallCommands = ''
      install -m 444 -D ${appimageContents}/Root.desktop $out/share/applications/Root.desktop
      substituteInPlace $out/share/applications/Root.desktop \
        --replace 'Exec=Root' 'Exec=rootapp %u' \
        --replace 'Icon=Root' 'Icon=rootapp'
      grep -q '^MimeType=' $out/share/applications/Root.desktop || printf '\nMimeType=x-scheme-handler/rootapp;\n' >> $out/share/applications/Root.desktop
      mkdir -p $out/share/icons/hicolor/512x512/apps $out/share/pixmaps
      cp ${appimageContents}/Root.png $out/share/icons/hicolor/512x512/apps/rootapp.png
      cp ${appimageContents}/Root.png $out/share/pixmaps/rootapp.png
      chmod -R u+w $out/share/icons
    '';

    meta = {
      description = "Root messaging platform packaged from the official upstream AppImage";
      longDescription = ''
        Voice, video, and chat plus powerful apps for communities. Packaged
        from the official Linux AppImage so it runs on NixOS and other Nix
        setups. GLib-Networking is added to GIO so the embedded WebKitGTK
        views (login and Cloudflare Turnstile) can make TLS connections, and
        the GStreamer plugin set is included so WebKitGTK media elements do
        not crash the web process.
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
