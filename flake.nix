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
          ];

          shellHook = ''
            export MIX_HOME="$PWD/.nix-mix"
            export HEX_HOME="$PWD/.nix-hex"
            export PATH="$MIX_HOME/bin:$MIX_HOME/escripts:$HEX_HOME/bin:$PATH"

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
