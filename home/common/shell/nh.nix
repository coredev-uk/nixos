{ meta, ... }:
{
  programs.nh = {
    enable = true;
    flake = "${meta.flakePath}";
    # Cleaning is system-wide: hosts/common/base (NixOS) and hosts/poseidon/extra.nix (nix-darwin's
    # nh.clean needs nix.enable, which Determinate Nix disables).
  };
}
