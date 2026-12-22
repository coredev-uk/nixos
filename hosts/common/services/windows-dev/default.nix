# windows-dev: a disposable Windows 11 VM for developing and testing Windows programs from Linux,
# mostly by coding agents. Runs beside the desktop on a virtual display; needs no GPU.
#
#   windows-dev build    install Windows unattended (about 20 minutes) and seal the clean disk
#   windows-dev up       start it and wait for ssh
#   windows-dev reset    back to the clean disk, in seconds
#   windows-dev          the other commands
#
# The Windows image (7 GB) is downloaded by `build`, not by Nix: as a store path it would be
# pushed to the binary cache with atlas. The account's password and ssh key are made by the first
# `build`, in ~/.local/share/windows-dev, and never enter the store.
{
  config,
  lib,
  meta,
  pkgs,
  ...
}:
let
  cfg = config.services.windowsDev;

  name = "windows-dev";
  mac = "52:54:00:5a:0a:02";
  ip = "192.168.122.20";

  # NixOS's libvirt has the Secure Boot firmware but no variable store with keys in it, and
  # without them Secure Boot is off: PlayReady wants it on.
  secureBootVars = pkgs.runCommand "secure-boot-vars.fd" { } ''
    ${pkgs.python3Packages.virt-firmware}/bin/virt-fw-vars \
      --input ${pkgs.qemu_kvm}/share/qemu/edk2-i386-vars.fd --output $out \
      --enroll-redhat --secure-boot
  '';

  # The setup disc, but for the password and key that `build` adds. Setup loads the drivers in
  # $WinPEDriver$ by itself. Only Microsoft-signed ones: an unsigned kernel driver makes Windows
  # refuse protected media.
  seed = pkgs.runCommand "${name}-seed" { } ''
    for driver in vioscsi NetKVM viogpudo vioserial viorng; do
      install -Dm644 -t "$out/\$WinPEDriver\$/$driver" ${pkgs.virtio-win}/$driver/w11/amd64/*.{inf,cat,sys}
      find ${pkgs.virtio-win}/$driver/w11/amd64 \( -name '*.dll' -o -name '*.exe' \) \
        -exec install -m644 -t "$out/\$WinPEDriver\$/$driver" {} +
    done
    install -m644 ${pkgs.virtio-win}/guest-agent/qemu-ga-x86_64.msi $out/
    install -m644 ${./autounattend.xml} $out/autounattend.xml
    # PowerShell 5.1 reads a script without a byte-order mark as ANSI.
    for script in ${./setup.ps1} ${./launch.ps1}; do
      { printf '\xef\xbb\xbf'; cat $script; } > "$out/$(stripHash $script)"
    done
  '';

  # `disk` is a volume of libvirt's default pool. @STATE@ is filled in by the script. The discs keep
  # their owner: libvirt would hand them to root, and the script couldn't check them again.
  domain =
    { disk, install }:
    pkgs.writeText "${name}.xml" ''
      <domain type='kvm'>
        <name>${name}</name>
        <uuid>5b0c6d0e-7a53-4c1b-9d53-2f3f6f6e1a02</uuid>
        <memory unit='GiB'>${toString cfg.memoryGiB}</memory>
        <vcpu placement='static'>${toString (cfg.cores * 2)}</vcpu>
        <iothreads>1</iothreads>
        <os>
          <type arch='x86_64' machine='q35'>hvm</type>
          <loader readonly='yes' secure='yes' type='pflash' format='raw'>/run/libvirt/nix-ovmf/edk2-x86_64-secure-code.fd</loader>
          <nvram template='${secureBootVars}' templateFormat='raw' format='raw'>/var/lib/libvirt/qemu/nvram/${name}_VARS.fd</nvram>
        </os>
        <features>
          <acpi/><apic/><smm state='on'/><vmport state='off'/>
          <hyperv mode='custom'>
            <relaxed state='on'/><vapic state='on'/><spinlocks state='on' retries='8191'/>
            <vpindex state='on'/><runtime state='on'/><synic state='on'/>
            <stimer state='on'><direct state='on'/></stimer>
            <reset state='on'/><frequencies state='on'/><tlbflush state='on'/><ipi state='on'/>
          </hyperv>
        </features>
        <cpu mode='host-passthrough' check='none' migratable='off'>
          <topology sockets='1' dies='1' cores='${toString cfg.cores}' threads='2'/>
          <feature policy='require' name='topoext'/>
          <feature policy='disable' name='svm'/>
        </cpu>
        <clock offset='utc'>
          <timer name='rtc' tickpolicy='catchup'/>
          <timer name='pit' tickpolicy='delay'/>
          <timer name='hpet' present='no'/>
          <timer name='hypervclock' present='yes'/>
        </clock>
        <pm><suspend-to-mem enabled='no'/><suspend-to-disk enabled='no'/></pm>
        <devices>
          <emulator>/run/libvirt/nix-emulators/qemu-system-x86_64</emulator>
          <controller type='scsi' model='virtio-scsi'><driver iothread='1'/></controller>
          <disk type='volume' device='disk'>
            <driver name='qemu' type='qcow2' discard='unmap'/>
            <source pool='default' volume='${disk}'/>
            <target dev='sda' bus='scsi'/>
            <boot order='1'/>
          </disk>
          ${lib.optionalString install ''
            <disk type='file' device='cdrom'>
              <driver name='qemu' type='raw'/>
              <source file='@STATE@/windows.iso'><seclabel model='dac' relabel='no'/></source>
              <target dev='sdb' bus='sata'/><readonly/>
              <boot order='2'/>
            </disk>
            <disk type='file' device='cdrom'>
              <driver name='qemu' type='raw'/>
              <source file='@STATE@/seed.iso'><seclabel model='dac' relabel='no'/></source>
              <target dev='sdc' bus='sata'/><readonly/>
            </disk>
          ''}
          <interface type='network'>
            <mac address='${mac}'/>
            <source network='default'/>
            <model type='virtio'/>
            ${lib.optionalString install "<link state='down'/>"}
          </interface>
          <video><model type='virtio' heads='1' primary='yes'><resolution x='1920' y='1080'/></model></video>
          <graphics type='vnc' port='-1' autoport='yes' listen='127.0.0.1'/>
          <input type='tablet' bus='usb'/>
          <sound model='ich9'/>
          <channel type='unix'><target type='virtio' name='org.qemu.guest_agent.0'/></channel>
          <tpm model='tpm-crb'><backend type='emulator' version='2.0'/></tpm>
          <memballoon model='none'/>
          <rng model='virtio'><backend model='random'>/dev/urandom</backend></rng>
        </devices>
      </domain>
    '';

  script = pkgs.writeShellApplication {
    inherit name;
    # windows-dev.sh's directive only reaches treefmt; the prelude below moves it off the top.
    excludeShellChecks = [ "SC2016" ];
    runtimeInputs = with pkgs; [
      coreutils
      curl
      gnugrep
      gnused
      iconv
      libvirt
      openssh
      virt-viewer
      xorriso
    ];
    text = ''
      name=${name}
      mac=${mac}
      ip=${ip}
      reservation="<host mac='${mac}' name='${name}' ip='${ip}'/>"
      iso_url=${lib.escapeShellArg cfg.iso.url}
      iso_sha256=${cfg.iso.sha256}
      disk_size=${toString cfg.diskGiB}G
      seed=${seed}
      install_xml=${
        domain {
          disk = "${name}-clean.qcow2";
          install = true;
        }
      }
      run_xml=${
        domain {
          disk = "${name}.qcow2";
          install = false;
        }
      }
    ''
    + builtins.readFile ./windows-dev.sh;
  };
in
{
  options.services.windowsDev = {
    enable = lib.mkEnableOption "windows-dev, a disposable Windows 11 VM for development";

    memoryGiB = lib.mkOption {
      type = lib.types.ints.positive;
      default = 10;
      description = "The VM's memory while it runs.";
    };

    cores = lib.mkOption {
      type = lib.types.ints.positive;
      default = 4;
      description = "The VM's CPU cores, of two threads each.";
    };

    diskGiB = lib.mkOption {
      type = lib.types.ints.positive;
      default = 100;
      description = "The disk's size as Windows sees it; the image takes what is used.";
    };

    iso = {
      url = lib.mkOption {
        type = lib.types.str;
        description = "The Windows installation image.";
      };
      sha256 = lib.mkOption {
        type = lib.types.str;
        description = "The image's SHA-256, in hex.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    # Windows 11 Enterprise Evaluation 25H2 (26200.6584): free, for testing, 90 days from each
    # `build`. Its terms don't cover using it as an everyday Windows.
    services.windowsDev.iso = {
      url = lib.mkDefault "https://software-static.download.prss.microsoft.com/dbazure/888969d5-f34g-4e03-ac9d-1f9786c66749/26200.6584.250915-1905.25h2_ge_release_svc_refresh_CLIENTENTERPRISEEVAL_OEMRET_x64FRE_en-us.iso";
      sha256 = lib.mkDefault "a61adeab895ef5a4db436e0a7011c92a2ff17bb0357f58b13bbc4062e535e7b9";
    };

    virtualisation.libvirtd = {
      enable = true;
      qemu.swtpm.enable = true;
    };
    users.users.${meta.username}.extraGroups = [ "libvirtd" ];

    environment.systemPackages = [
      script
      pkgs.virt-viewer
    ];
  };
}
