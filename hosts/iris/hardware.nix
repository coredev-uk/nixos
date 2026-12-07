{ lib, modulesPath, ... }:
{
  imports = [
    # Oracle Cloud: the boot loader, serial console, NTP and the root and ESP filesystems by label,
    # plus system.build.OCIImage for the first install, imported as a custom image.
    (modulesPath + "/virtualisation/oci-image.nix")
  ];

  nixpkgs.hostPlatform = "x86_64-linux";

  # VM.Standard.E2.1.Micro has 1 GB of RAM, and evaluating a host's system takes about 800 MB,
  # which system.autoUpgrade does here every morning. zram (common/base) alone can't hold that.
  swapDevices = [
    {
      device = "/var/lib/swapfile";
      size = 2048;
    }
  ];

  # No LVFS firmware for a VM.
  services.fwupd.enable = lib.mkForce false;
}
