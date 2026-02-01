{
  description = "Calgary Home Search dev environment";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-24.11";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};

        # Playwright Chromium runtime dependencies
        playwrightDeps = with pkgs; [
          glib
          nss
          nspr
          atk
          at-spi2-atk
          at-spi2-core
          cups
          dbus
          expat
          libdrm
          libxkbcommon
          mesa
          xorg.libX11
          xorg.libXcomposite
          xorg.libXdamage
          xorg.libXext
          xorg.libXfixes
          xorg.libXrandr
          xorg.libxcb
          pango
          cairo
          alsa-lib
          systemd # libudev
        ];
      in
      {
        devShells.default = pkgs.mkShell {
          buildInputs = with pkgs; [
            # Elixir / Erlang
            elixir_1_18
            erlang_27
            rebar3

            # Database
            postgresql_16

            # Node.js (for asset building)
            nodejs_22

            # File watching
            inotify-tools

            # Useful tools
            git
            curl
          ] ++ playwrightDeps;

          shellHook = ''
            export MIX_HOME="$PWD/.nix-mix"
            export HEX_HOME="$PWD/.nix-hex"
            export PATH="$MIX_HOME/bin:$MIX_HOME/escripts:$HEX_HOME/bin:$PATH"

            # Playwright needs system libs on LD_LIBRARY_PATH
            export LD_LIBRARY_PATH="${pkgs.lib.makeLibraryPath playwrightDeps}:$LD_LIBRARY_PATH"

            # Ensure mix tooling is available
            mix local.hex --if-missing --force 2>/dev/null
            mix local.rebar --if-missing --force 2>/dev/null

            # Load .env if it exists (for HouseSigma credentials, etc.)
            set -a
            [ -f .env ] && source .env
            set +a

            echo "Calgary Home Search dev shell loaded"
            echo "  Elixir: $(elixir --version | tail -1)"
            echo "  Node:   $(node --version)"
            echo "  Pg:     $(psql --version)"
          '';

          LANG = "C.UTF-8";
          ELIXIR_ERL_OPTIONS = "+fnu";
          ERL_AFLAGS = "-kernel shell_history enabled";
        };
      });
}
