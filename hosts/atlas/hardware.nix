{
  inputs,
  lib,
  meta,
  ...
}:

{
  imports = [
    inputs.disko.nixosModules.disko
    (import ./disks.nix { inherit lib; })
    ./backup.nix

    ../common/hardware/bluetooth.nix
    ../common/hardware/nvidia.nix
    ../common/hardware/razer.nix
  ];

  nixpkgs.hostPlatform = "x86_64-linux";

  hardware.cpu.amd.updateMicrocode = true;
  services.fstrim.enable = true;

  # amd-pstate-epp active + powersave: EPP picks idle vs boost (xanmod's performance default pins
  # it). GameMode switches to performance during games.
  boot.kernelParams = [ "amd_pstate=active" ];
  powerManagement.cpuFreqGovernor = "powersave";
  systemd.services.cpu-epp = {
    description = "Set the CPU energy-performance preference";
    after = [ "cpufreq.service" ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig.Type = "oneshot";
    script = ''
      for epp in /sys/devices/system/cpu/cpu*/cpufreq/energy_performance_preference; do
        echo balance_performance > "$epp"
      done
    '';
  };

  services = {
    # sched_ext; `scxctl stop` (or stopping scx_loader) falls back to EEVDF.
    scx-loader = {
      enable = true;
      config.default_sched = "scx_lavd";
    };

    # Monthly scrub (once per filesystem despite many subvolume mounts).
    btrfs.autoScrub.enable = true;

    # SMART health of both NVMe drives (NixOS's SN770, Windows' MP600). Only what backup.nix sends
    # to the NAS survives an SN770 failure, so a failing check pops a desktop notification as well
    # as wall.
    smartd = {
      enable = true;
      notifications.systembus-notify.enable = true;
    };
  };

  # Nested subvolumes stay out of /home snapshots: caches and omp sessions churn too much
  # (btrfs commits stalled up to 3.5s). `v` won't convert an existing plain directory.
  systemd.tmpfiles.rules =
    let
      home = meta.homeDirectory;
      owner = "${meta.username} users";
    in
    [
      "d ${home}/.local 0755 ${owner} -"
      "v ${home}/.local/cache 0755 ${owner} -"
      "v ${home}/.omp 0755 ${owner} -"
    ];
}
