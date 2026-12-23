# Experimental Linux handwriting input methods for the current user session.
# Nothing is installed system-wide; see desktop/linux/TEST-NIXOS.md.
{ lib
, stdenvNoCC
, python3
, gobject-introspection
, wrapGAppsHook3
, makeWrapper
, gtk3
, gtk-layer-shell
, webkitgtk_4_1
, glib-networking
, ibus
}:

let
  python = python3.withPackages (ps: [ ps.pygobject3 ps.pycairo ]);
  root = ../..;
in
stdenvNoCC.mkDerivation {
  pname = "inkcommons-linux-input";
  version = "0.1.0";

  # Keep the repository layout: asset_server.py serves files relative to it.
  src = lib.fileset.toSource {
    inherit root;
    fileset = lib.fileset.unions [
      (lib.fileset.fileFilter (file: file.hasExt "py" || file.hasExt "sh") ./.)
      ../../android/app/src/main/assets
      ../../prototype/worker.js
      ../../prototype/mixed-reading.mjs
      ../../desktop/macos/Tests/fixtures/bonjour.json
    ];
  };

  nativeBuildInputs = [ gobject-introspection wrapGAppsHook3 makeWrapper ];
  buildInputs = [ gtk3 gtk-layer-shell webkitgtk_4_1 glib-networking ibus ];

  dontBuild = true;
  dontWrapGApps = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/inkcommons-inputs $out/bin
    cp -r . $out/share/inkcommons-inputs/
    runHook postInstall
  '';

  postFixup = ''
    linux=$out/share/inkcommons-inputs/desktop/linux
    wrap() {
      makeWrapper ${python.interpreter} "$out/bin/$1" "''${gappsWrapperArgs[@]}" \
        --set PYTHONDONTWRITEBYTECODE 1 ''${2:+--add-flags "$linux/$2"}
    }
    wrap inkcommons-wayland-im inkcommons_wayland.py
    wrap inkcommons-ibus inkcommons_ibus.py
    wrap inkcommons-sample-editor sample_editor.py
    # Interpreter with the same libraries, for the tests.
    wrap inkcommons-python
  '';

  passthru = { inherit python; };

  meta = {
    description = "Experimental handwriting input methods (Wayland input-method-v2 and IBus)";
    homepage = "https://github.com/InkCommons/inputs";
    platforms = lib.platforms.linux;
    mainProgram = "inkcommons-wayland-im";
  };
}
