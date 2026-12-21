{
  lib,
  pkgs,
  meta,
  ...
}:
let
  # kvm-relink: the KVM switch keeps the screens looking connected, so the GPU never sees a switch
  # back and goes on sending over a link the primary screen (VRR, Adaptive-Sync Extended) never
  # trained. That screen then drops the link itself about 30 s later and flashes black about six
  # times while it relinks. Turning it off and on right after the switch retrains the link at once:
  # one blink instead. The KVM's USB2 hub (0bda:5411) reappearing is the switch back; its USB3 hub
  # (0bda:0411) also drops and comes back on its own every few minutes, so it can't be the trigger.
  kvmRelink = pkgs.writeShellApplication {
    name = "kvm-relink";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.jq
      pkgs.systemd
    ];
    # hyprctl from PATH matches the running compositor.
    text = ''
      screen=${lib.escapeShellArg (lib.removePrefix "desc:" (builtins.head meta.monitors).output)}

      relink() {
        # Let the video switch settle first: relinking straight away is too early, and the
        # screen still drops its link ~10 s later.
        sleep 0.3
        local output
        # Only a screen that is on: a DPMS wake retrains the link anyway.
        output=$(hyprctl -j monitors | jq -r --arg d "$screen" \
          'first(.[] | select(.description == $d and .dpmsStatus) | .name) // empty')
        [ -n "$output" ] || return 0
        hyprctl dispatch "hl.dsp.dpms({ action = \"disable\", monitor = \"$output\" })" >/dev/null
        sleep 0.3
        hyprctl dispatch "hl.dsp.dpms({ action = \"enable\", monitor = \"$output\" })" >/dev/null
        echo "relinked $output"
      }

      # Each event is KEY=value lines ending in a blank line.
      action="" product=""
      stdbuf -oL udevadm monitor --kernel --property --subsystem-match=usb/usb_device |
        while IFS= read -r line; do
          case $line in
          ACTION=*) action=''${line#ACTION=} ;;
          PRODUCT=*) product=''${line#PRODUCT=} ;;
          "")
            if [ "$action" = add ] && [[ $product == bda/5411/* ]]; then
              relink
            fi
            action="" product=""
            ;;
          esac
        done
    '';
  };
in
{
  imports = [
    # NZXT Kraken Elite in atlas.
    ../common/programs/kraken-lcd
  ];

  # Primary screen takes workspaces 1-5, the second 6-10. Sunshine's headless STREAM output
  # (hosts/common/desktop/gaming.nix) opens on "tv", which comes back to it on the next stream.
  wayland.windowManager.hyprland.settings.workspace_rule =
    lib.genList (i: {
      workspace = toString (i + 1);
      monitor = (builtins.elemAt meta.monitors (if i < 5 then 0 else 1)).output;
      default = i == 0 || i == 5;
    }) 10
    ++ [
      {
        workspace = "name:tv";
        monitor = "STREAM";
        default = true;
      }
    ];

  systemd.user.services.kvm-relink = {
    Unit = {
      Description = "Retrain the primary screen's link after a KVM switch back";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = lib.getExe kvmRelink;
      Restart = "on-failure";
      RestartSec = 5;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
