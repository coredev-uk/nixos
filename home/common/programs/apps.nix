# GUI apps on every graphical host, NixOS (common/desktop) and macOS (home/default.nix).
{
  imports = [
    ./discord.nix
    ./ghostty
    ./helium.nix
    ./paseo.nix
    ./vicinae
    ./zen.nix
  ];
}
