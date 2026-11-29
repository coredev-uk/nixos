{
  lib,
  meta,
  pkgs,
  ...
}:
let
  # Home Assistant's address on the IoT VLAN (home-ops: kubernetes/apps/default/home-assistant).
  homeAssistant = "192.168.130.20";
  stateDir = "/var/lib/btproxy";
  # home-ops: the nodes' network (talos) and the default LAN.
  clusterNodes = "192.168.110.0/24";
  lan = "192.168.100.0/24";
in
{
  imports = [
    ../common/services/auto-upgrade.nix
    ./metrics.nix
    ./watchdog.nix
  ];

  # Key-only SSH (common/services/openssh.nix) and no password set for the user.
  security.sudo.wheelNeedsPassword = false;

  # zsh is the login shell, and no Home Manager writes its rc here: an empty one keeps
  # zsh-newuser-install's menu off every SSH login.
  systemd.tmpfiles.rules = [ "f ${meta.homeDirectory}/.zshrc 0644 ${meta.username} users -" ];

  # Bluetooth proxy for Home Assistant, which adds it through the ESPHome integration (port 6053,
  # found over mDNS). Kernel backend: btproxy drives the adapter itself, so no BlueZ/bluetoothd.
  # Hardening follows upstream's unit (contrib/systemd/btproxy.service): root for the Bluetooth
  # management socket and CAP_NET_RAW, the rest taken away.
  systemd.services.btproxy = {
    description = "btproxy, ESPHome-compatible Bluetooth proxy";
    wants = [ "network-online.target" ];
    after = [ "network-online.target" ];
    wantedBy = [ "multi-user.target" ];

    # The API encryption key, made once on the host and kept out of Git; Home Assistant asks for it
    # when the proxy is added: `sudo cat /var/lib/btproxy/api.key`.
    preStart = ''
      if [ ! -s ${stateDir}/api.key ]; then
        (umask 077; head -c 32 /dev/urandom | base64 > ${stateDir}/api.key)
      fi
    '';

    serviceConfig = {
      ExecStart = lib.escapeShellArgs [
        (lib.getExe pkgs.btproxy)
        "-name"
        "hermes"
        "-friendly-name"
        "Hermes"
        "-backend"
        "kernel"
        "-bond-dir"
        "${stateDir}/bonds"
        "-encryption-key-file"
        "${stateDir}/api.key"
      ];
      Restart = "always";
      RestartSec = 5;

      # Bonded devices' keys and the API key.
      StateDirectory = [
        "btproxy"
        "btproxy/bonds"
      ];
      StateDirectoryMode = "0700";

      NoNewPrivileges = true;
      ProtectSystem = "strict";
      ProtectHome = true;
      PrivateTmp = true;
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectKernelLogs = true;
      ProtectControlGroups = true;
      RestrictNamespaces = true;
      RestrictRealtime = true;
      RestrictSUIDSGID = true;
      LockPersonality = true;
      MemoryDenyWriteExecute = true;
      SystemCallArchitectures = "native";
      # AF_NETLINK: network interfaces, for mDNS. AF_BLUETOOTH: the adapter and the HCI monitor.
      RestrictAddressFamilies = [
        "AF_UNIX"
        "AF_INET"
        "AF_INET6"
        "AF_NETLINK"
        "AF_BLUETOOTH"
      ];
    };
  };

  # Thread border router on Apple's Thread network, a few metres from the desk: a Sonoff Dongle Plus
  # MG24 flashed with OpenThread RCP 2.7.2.0 (460800 baud, software flow control, so no hardware
  # flow control here). Home Assistant drives it through the otbr integration and gave it the
  # network's credentials when it was added. The module also runs Avahi, which shares 5353 with
  # btproxy's responder.
  services.openthread-border-router = {
    enable = true;
    backboneInterfaces = [ "end0" ];
    radio = {
      device = "/dev/serial/by-id/usb-SONOFF_SONOFF_Dongle_Plus_MG24_6c221fe33475f011a2ddaa2f1045c30f-if00-port0";
      baudRate = 460800;
    };
    # No authentication: Home Assistant only (firewall below).
    rest.listenAddress = "0.0.0.0";
  };

  networking.firewall = {
    # btproxy's mDNS answers, for Home Assistant's discovery.
    allowedUDPPorts = [ 5353 ];
    # The APIs, btproxy's (6053) and the border router's (8081), for Home Assistant only; the rest
    # of the IoT VLAN can't reach them. From the cluster's nodes (pods leave masqueraded to them):
    # Alertmanager's heartbeat to Gatus (8080) and Prometheus's scrape of node_exporter (9100).
    # The LAN can look at Gatus.
    extraCommands = ''
      iptables -A nixos-fw -p tcp -s ${homeAssistant} -m multiport --dports 6053,8081 -j nixos-fw-accept
      iptables -A nixos-fw -p tcp -s ${clusterNodes} -m multiport --dports 8080,9100 -j nixos-fw-accept
      iptables -A nixos-fw -p tcp -s ${lan} --dport 8080 -j nixos-fw-accept
    '';
  };
}
