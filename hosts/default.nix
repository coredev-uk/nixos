{
  config,
  meta,
  inputs,
  lib,
  outputs,
  pkgs,
  ...
}:
let
  # Shared by nix.settings and Determinate's nix.custom.conf. attic.hera.ac/coredev holds what CI
  # builds for atlas, poseidon and hermes (.github/workflows/hosts.yml); Attic lives in home-ops.
  substituters = [
    "https://attic.hera.ac/coredev"
    "https://nix-citizen.cachix.org"
    "https://nix-community.cachix.org"
  ];
  trustedPublicKeys = [
    "coredev:g2+SrYgQg5HPBFIFHqHszqjvH7n52Zi3HVraAlY0kl8="
    "nix-citizen.cachix.org-1:lPMkWc2X8XD4/7YPEEwXKKBg+SVbYTVrAaLA2wQTKCo="
    "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
    "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
  ];
  # Caches a project may add for an untrusted user: devenv's, which devenv projects (sona-go) ask for.
  trustedSubstituters = [ "https://devenv.cachix.org" ];

  # Every input but `self` (its source changes per commit, which rebuilt the system and kept CI
  # from skipping atlas as cached) and the non-flake inputs. nixpkgs comes from the nixpkgs.flake.*
  # defaults on NixOS.
  registryInputs = removeAttrs inputs [
    "self"
    "nixpkgs"
    "impeccable"
    "taste-skill"
  ];
in
{
  imports = [
    (./. + "/${meta.hostname}/boot.nix")
    (./. + "/${meta.hostname}/hardware.nix")
  ]
  # Optional per-host extras
  ++ lib.optional (builtins.pathExists (
    ./. + "/${meta.hostname}/extra.nix"
  )) ./${meta.hostname}/extra.nix
  # Desktop config
  ++ lib.optional meta.isDesktop ./common/desktop;

  _module.args.theme = import ../lib/theme { inherit pkgs; };

  nixpkgs = {
    overlays = [
      outputs.overlays.additions
      outputs.overlays.modifications
    ];

    config = {
      allowUnfree = true;
      joypixels.acceptLicense = true;
    };
  };

  nix = lib.mkIf config.nix.enable {
    registry = lib.mapAttrs (_: flake: { inherit flake; }) registryInputs;

    # Flakes only, no channels.
    channel.enable = false;

    optimise.automatic = true;
    settings = {
      warn-dirty = false;
      experimental-features = [
        "nix-command"
        "flakes"
      ];

      inherit substituters;
      trusted-substituters = trustedSubstituters;
      trusted-public-keys = trustedPublicKeys;
    };
  };

  # Determinate owns nix.conf when nix.enable is false (poseidon); nix.registry and nixpkgs.flake.*
  # need nix.enable too. The registry is written by hand, with nixpkgs as the system's (nix-darwin
  # follows unstable), and nix-path points <nixpkgs> at it instead of Determinate's nixpkgs-weekly.
  environment.etc = lib.mkIf (!config.nix.enable) {
    "nix/nix.custom.conf".text = ''
      warn-dirty = false
      nix-path = nixpkgs=flake:nixpkgs
      extra-substituters = ${lib.concatStringsSep " " substituters}
      extra-trusted-substituters = ${lib.concatStringsSep " " trustedSubstituters}
      extra-trusted-public-keys = ${lib.concatStringsSep " " trustedPublicKeys}
    '';

    "nix/registry.json".text = builtins.toJSON {
      version = 2;
      flakes = lib.mapAttrsToList (id: flake: {
        exact = true;
        from = {
          type = "indirect";
          inherit id;
        };
        to = {
          type = "path";
          path = flake.outPath;
        }
        // lib.filterAttrs (
          n: _:
          lib.elem n [
            "lastModified"
            "rev"
            "revCount"
            "narHash"
          ]
        ) flake;
      }) (registryInputs // { nixpkgs = inputs.unstable; });
    };
  };
}
