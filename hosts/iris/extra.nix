{ meta, ... }:
{
  imports = [
    ../common/services/auto-upgrade.nix
    ./caddy.nix
    ./headscale.nix
  ];

  # Key-only SSH (common/services/openssh.nix) and no password set for the user.
  security.sudo.wheelNeedsPassword = false;

  # zsh is the login shell, and no Home Manager writes its rc here: an empty one keeps
  # zsh-newuser-install's menu off every SSH login.
  systemd.tmpfiles.rules = [ "f ${meta.homeDirectory}/.zshrc 0644 ${meta.username} users -" ];
}
