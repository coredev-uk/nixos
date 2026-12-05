{
  pkgs,
  lib,
  options,
  meta,
  ...
}:
{
  imports = [
    ./locale.nix
  ]
  # Bare metal only: WSL has its own kernel, swap, no VT/firmware, no SSH.
  ++ lib.optionals (!meta.isWSL) [
    ./boot.nix
    ./console.nix
    ./hardware.nix
    ./zramswap.nix

    ../services/fail2ban.nix
    ../services/openssh.nix
  ];

  networking = {
    hostName = meta.hostname;
    useDHCP = lib.mkDefault true;
  };

  environment.systemPackages = (import ./packages.nix { inherit pkgs; }).basePackages;

  programs = {
    zsh.enable = true;

    nh = {
      enable = true;
      flake = meta.flakePath;
      # Daily to match the nightly auto-upgrade, which adds a generation each night.
      clean = {
        enable = true;
        dates = "daily";
        extraArgs = "--keep 3 --keep-since 3d";
      };
    };
  };

  services = {
    # hermes's nixpkgs (flake.nix) is still 26.05, which predates journald.settings.
    journald =
      if options.services.journald ? settings then
        { settings.Journal.SystemMaxUse = lib.mkDefault "250M"; }
      else
        { extraConfig = lib.mkDefault "SystemMaxUse=250M"; };

    # LVFS firmware; UEFI capsule updates need fwupd's EFI binary signed with lanzaboote's keys.
    fwupd.enable = !meta.isWSL;
  };

  # Build logs in /nix/var/log/nix/drvs otherwise pile up forever. Option is new in 26.11, so
  # hermes's 26.05 skips it.
  nix = lib.optionalAttrs (options.nix ? buildLogRetention) { buildLogRetention = "30d"; };

  # No sudo.execWheelOnly: btrbk runs as its own user and needs sudo for btrfs.
  security = {
    polkit.enable = true;
    rtkit.enable = true;
  };

  # home-manager profile dir
  systemd.tmpfiles.rules = [
    "d /nix/var/nix/profiles/per-user/${meta.username} 0755 ${meta.username} root"
  ];
}
