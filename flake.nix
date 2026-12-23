{
  description = "InkCommons Inputs: experimental Linux handwriting input methods";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
      app = pkgs: program: {
        type = "app";
        program = "${self.packages.${pkgs.stdenv.hostPlatform.system}.default}/bin/${program}";
        meta.description = "InkCommons experimental handwriting input (${program})";
      };
    in
    {
      packages = forAllSystems (pkgs: rec {
        inkcommons-linux-input = pkgs.callPackage ./desktop/linux/package.nix { };
        default = inkcommons-linux-input;
      });

      apps = forAllSystems (pkgs: {
        # Wayland input-method-v2 (COSMIC, wlroots compositors such as sway).
        default = app pkgs "inkcommons-wayland-im";
        wayland = app pkgs "inkcommons-wayland-im";
        # GTK editor with ordinary and password fields for manual checks.
        sample-editor = app pkgs "inkcommons-sample-editor";
        # IBus engine registered in an already running IBus session (GNOME, X11).
        ibus = app pkgs "inkcommons-ibus";
      });

      checks = forAllSystems (pkgs: {
        linux-input = pkgs.callPackage ./desktop/linux/checks.nix {
          inkcommons-linux-input = self.packages.${pkgs.stdenv.hostPlatform.system}.default;
        };
      });
    };
}
