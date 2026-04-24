{
  description = "Nix package for OpenClaude - open-source Claude Code alternative supporting multiple LLM backends";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    let
      overlay = final: prev: {
        openclaude = final.callPackage ./package.nix { };
      };
    in
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = import nixpkgs {
          inherit system;
          config.allowUnfree = true;
          overlays = [ overlay ];
        };
      in
      {
        packages = {
          default = pkgs.openclaude;
          openclaude = pkgs.openclaude;
        };

        apps = {
          default = {
            type = "app";
            program = "${pkgs.openclaude}/bin/openclaude";
          };
          openclaude = {
            type = "app";
            program = "${pkgs.openclaude}/bin/openclaude";
          };
        };

        devShells.default = pkgs.mkShell {
          buildInputs = with pkgs; [
            nixpkgs-fmt
            nix-prefetch-git
            cachix
          ];
        };
      }) // {
        overlays.default = overlay;
      };
}
