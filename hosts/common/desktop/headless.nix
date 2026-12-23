# headless: closes the desktop, the lock screen and the greeter, and leaves what runs without them
# (sshd, Paseo's daemon, the VMs). Run on a text console, Ctrl+Alt+F3, before leaving atlas to be
# used from elsewhere. Nothing suspends it then: only the desktop's hypridle does.
#
# `headless off`, or a reboot, brings the greeter back. After a reboot, run it again over ssh: until
# then no commit can be signed.
{ config, pkgs, ... }:
{
  environment.systemPackages = [
    (pkgs.writeShellApplication {
      name = "headless";
      runtimeInputs = [
        config.programs.uwsm.package
        pkgs.coreutils
        pkgs.liquidctl
        pkgs.gnused
        pkgs.openssh
        pkgs.procps
        pkgs.gnome-keyring
        pkgs.systemd
        pkgs.util-linux
      ];
      text = builtins.readFile ./headless.sh;
    })
  ];
}
