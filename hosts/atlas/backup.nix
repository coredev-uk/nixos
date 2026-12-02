{ meta, pkgs, ... }:
let
  btrfs = "${pkgs.btrfs-progs}/bin/btrfs";
  home = meta.homeDirectory;
  steam = "${home}/.local/share/Steam";

  # NAS share on expanse (UniFi UNAS, home-ops), quota 100 GB. NFSv4 paths drop the
  # /var/nfs/shared prefix that showmount lists, like the cluster's /Kopiur mount.
  nasMount = "/mnt/expanse/btrbk_snapshots";

  # Read-only /home snapshot at a fixed path, so restic finds the previous backup of the same
  # paths and only rereads changed files. Nested subvolumes (games, Steam, .local/cache, .omp)
  # come out as empty directories, which keeps them out of the backup.
  homeSnapshot = "/.snapshots/restic-home";
in
{
  fileSystems.${nasMount} = {
    device = "expanse.internal:/btrbk_snapshots";
    fsType = "nfs";
    options = [
      "noauto"
      "x-systemd.automount"
      "x-systemd.idle-timeout=10min"
      "x-systemd.mount-timeout=30s"
    ];
  };

  services = {
    # Hourly /home snapshots into @snapshots (disks.nix): local undo only, same disk as the data.
    # Off-machine copies are restic's job below.
    btrbk.instances.btrbk = {
      onCalendar = "hourly";
      settings = {
        timestamp_format = "long";
        snapshot_preserve_min = "1d";
        snapshot_preserve = "24h 7d 2w";
        snapshot_dir = "/.snapshots";
        subvolume."/home" = { };
      };
    };

    # Daily encrypted backup to the NAS of what Nix can't rebuild. The password lives only in
    # /var/lib/restic/password (root, 0600; keep a copy in the password manager): losing it
    # loses the backups.
    restic.backups.expanse = {
      repository = "${nasMount}/${meta.hostname}";
      passwordFile = "/var/lib/restic/password";
      initialize = true;
      inhibitsSleep = true;
      timerConfig = {
        OnCalendar = "daily";
        Persistent = true;
        RandomizedDelaySec = "1h";
      };

      backupPrepareCommand = ''
        set -eu
        if [ -e ${homeSnapshot} ]; then ${btrfs} subvolume delete ${homeSnapshot}; fi
        ${btrfs} subvolume snapshot -r /home ${homeSnapshot}
      '';
      backupCleanupCommand = ''
        if [ -e ${homeSnapshot} ]; then ${btrfs} subvolume delete ${homeSnapshot}; fi
      '';

      # Lines are glob patterns (restic --files-from).
      paths = [
        homeSnapshot
        "/persist"
        # Secure Boot keys, paired Bluetooth devices, saved Wi-Fi, RGB profiles.
        "/var/lib/sbctl"
        "/var/lib/bluetooth"
        "/var/lib/NetworkManager"
        "/var/lib/OpenRGB"
        # VM definitions, UEFI vars and TPM state (BitLocker keys); the disk image is reinstallable.
        "/var/lib/libvirt/qemu"
        "/var/lib/libvirt/swtpm"
        # Game saves: Steam Cloud data and each Proton prefix's user folder.
        "${steam}/userdata"
        "${steam}/steamapps/compatdata/*/pfx/drive_c/users/steamuser"
      ];

      exclude = [
        # Toolchains, package caches and container images: re-downloaded on demand.
        ".cache"
        ".debug"
        ".npm"
        ".pnpm-store"
        ".local/share/pnpm"
        ".cargo/registry"
        ".cargo/git"
        ".rustup"
        "go/pkg"
        ".nuget/packages"
        ".local/share/containers"
        ".local/share/flatpak"
        ".local/share/mise"
        ".local/share/xwin-sdk"
        ".local/share/BeamMP-Launcher"
        ".local/share/leonida/cache"
        ".local/share/Trash"
        "node_modules"
        # Electron and Chromium caches (Discord alone is 3.6 GB).
        ".config/*/Cache"
        ".config/*/Code Cache"
        ".config/*/GPUCache"
        ".config/*/DawnCache"
        ".config/*/Service Worker/CacheStorage"
      ];
      extraBackupArgs = [
        # Cargo target/, pytest and ruff caches mark themselves with CACHEDIR.TAG.
        "--exclude-caches"
        # Guards the 100 GB quota against a stray download or disk image.
        "--exclude-larger-than=4G"
      ];
      pruneOpts = [
        "--keep-daily 7"
        "--keep-weekly 4"
        "--keep-monthly 6"
      ];
    };
  };

  systemd.services.restic-backups-expanse.unitConfig.RequiresMountsFor = [ nasMount ];
}
