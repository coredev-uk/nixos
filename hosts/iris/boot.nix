{ lib, meta, ... }:
{
  imports = [
    ../common/base
    ../common/users/${meta.username}
  ];

  # Never bump (gates stateful migrations).
  system.stateVersion = "26.11";

  boot.loader = {
    # Oracle's image module (hardware.nix) boots with GRUB, installed as the removable EFI loader;
    # the instance's firmware variables aren't ours to write.
    systemd-boot.enable = lib.mkForce false;
    efi.canTouchEfiVariables = lib.mkForce false;
  };
}
