_: {
  imports = [
    ../common/services/auto-upgrade.nix
    # Downloaded prebuilt binaries.
    ../common/base/nix-ld.nix
    # Windows-side files (windows/apply.ps1).
    ./windows
  ];
}
