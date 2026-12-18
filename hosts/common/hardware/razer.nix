{ meta, ... }:
{
  # Daemon only; the bar reads peripheral batteries over D-Bus.
  hardware.openrazer = {
    enable = true;
    batteryNotifier = {
      enable = true;
      percentage = 20;
    };
    users = [ meta.username ];
  };

  # The module wants the daemon in every graphical session, the greeter's included; as `greeter`
  # (not in the openrazer group, home /var/empty) it crash-loops on ~/.config at every boot.
  systemd.user.services.openrazer-daemon.unitConfig.ConditionUser = meta.username;
}
