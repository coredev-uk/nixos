# Zigbee for Home Assistant: the flat's Hive heating (SLR2c receiver, SLT3c thermostat) on a Sonoff
# Dongle Plus MG24 running EmberZNet 8.0.2 (115200 baud, no hardware flow control). Zigbee2MQTT
# drives it and publishes to Mosquitto, which Home Assistant's MQTT integration reads (discovery
# under homeassistant/). Ports are opened in extra.nix.
{ lib, ... }:
let
  dongle = "/dev/serial/by-id/usb-SONOFF_SONOFF_Dongle_Plus_MG24_6c221fe33475f011a2ddaa2f1045c30f-if00-port0";
  secrets = "/var/lib/zigbee-secrets";
  dataDir = "/var/lib/zigbee2mqtt";
in
{
  # The MQTT passwords and the Zigbee network key, made once on the host and kept out of Git.
  # Zigbee2MQTT reads its own from secret.yaml; Home Assistant's password is for its MQTT
  # integration: `sudo cat /var/lib/zigbee-secrets/homeassistant`.
  systemd.services.zigbee-secrets = {
    description = "MQTT passwords and the Zigbee network key";
    requiredBy = [
      "mosquitto.service"
      "zigbee2mqtt.service"
    ];
    before = [
      "mosquitto.service"
      "zigbee2mqtt.service"
    ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      StateDirectory = "zigbee-secrets";
      StateDirectoryMode = "0700";
      UMask = "0077";
    };
    script = ''
      for user in zigbee2mqtt homeassistant; do
        if [ ! -s ${secrets}/$user ]; then
          head -c 24 /dev/urandom | base64 | tr -d '/+=' > ${secrets}/$user
        fi
      done
      if [ ! -s ${dataDir}/secret.yaml ]; then
        key=$(od -An -tu1 -N16 /dev/urandom | tr -s ' \n' ',' | sed 's/^,//; s/,$//')
        install -d -m 0700 -o zigbee2mqtt -g zigbee2mqtt ${dataDir}
        printf 'network_key: [%s]\nmqtt_password: %s\n' "$key" "$(cat ${secrets}/zigbee2mqtt)" \
          > ${dataDir}/secret.yaml
        chown zigbee2mqtt:zigbee2mqtt ${dataDir}/secret.yaml
      fi
    '';
  };

  services.mosquitto = {
    enable = true;
    # Retained discovery and state are republished on restart; nothing to keep on the SD card.
    persistence = false;
    listeners = [
      {
        port = 1883;
        users =
          lib.genAttrs
            [
              "zigbee2mqtt"
              "homeassistant"
            ]
            (user: {
              passwordFile = "${secrets}/${user}";
              acl = [
                "readwrite zigbee2mqtt/#"
                "readwrite homeassistant/#"
              ];
            });
      }
    ];
  };

  services.zigbee2mqtt = {
    enable = true;
    inherit dataDir;
    # The module copies this over configuration.yaml on every start, so nothing Zigbee2MQTT would
    # generate and write back (network key, PAN IDs) can be left to it.
    settings = {
      version = 5;
      homeassistant.enabled = true;
      mqtt = {
        server = "mqtt://127.0.0.1:1883";
        user = "zigbee2mqtt";
        password = "!secret.yaml mqtt_password";
      };
      serial = {
        port = dongle;
        adapter = "ember";
        baudrate = 115200;
        rtscts = false;
      };
      advanced = {
        # Clear of Thread (Apple's network, channel 25) and the IoT Wi-Fi (channel 6).
        channel = 20;
        pan_id = 27013;
        ext_pan_id = [
          125
          122
          76
          112
          235
          134
          79
          179
        ];
        network_key = "!secret.yaml network_key";
        # The journal has it; no log files on the SD card. Warnings only: info logs every MQTT
        # message, a steady stream of writes to the SD card.
        log_output = [ "console" ];
        log_level = "warning";
      };
      # Devices go offline in Home Assistant when they stop answering: the receiver (mains) is
      # pinged after 10 minutes of silence, the thermostat (battery) is given 25 hours. Home
      # Assistant alerts on the receiver.
      availability.enabled = true;
      # Pairing and the device list, from the LAN (extra.nix).
      frontend = {
        enabled = true;
        host = "0.0.0.0";
        port = 8099;
      };
    };
  };

  systemd.services.zigbee2mqtt = {
    requires = [ "mosquitto.service" ];
    after = [ "mosquitto.service" ];
  };
}
