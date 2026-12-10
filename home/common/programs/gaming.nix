{
  config,
  lib,
  pkgs,
  theme,
  ...
}:
let
  m = theme.meridian;
  stripHash = str: builtins.substring 1 (-1) str;

  sunshine =
    name: verb: body:
    "${pkgs.writeShellScript "sunshine-${name}" ''
      systemctl --user ${verb} sunshine.service && ${body}
    ''}";
  notify =
    msg:
    "${lib.getExe' pkgs.libnotify "notify-send"} --app-name=Sunshine --icon=dev.lizardbyte.app.Sunshine Sunshine '${msg}'";
in
{
  programs.mangohud = {
    enable = true;

    settings = {
      table_columns = 2;
      hud_compact = true;
      width = 150;

      round_corners = 5;
      background_alpha = 0.4;
      background_color = stripHash m.plate;

      font_size = 20;
      text_outline = true;
      text_outline_color = stripHash m.ground;
      text_outline_thickness = 1.5;
      text_color = stripHash m.text;

      fps = true;
      fps_color_change = true;
      fps_value = "60,144";
      fps_color = "${stripHash m.alert},${stripHash m.caution},${stripHash m.ok}";
      fps_sampling_period = 500;
      fps_metrics = "avg,0.01";

      frametime = false;
      frame_timing = false;
      gpu_stats = false;
      cpu_stats = false;

      toggle_hud = "Shift_R+F12";
      toggle_fps_limit = "Shift_L+F1";
    };
  };

  # BeamMP launcher must stay open and only logs, so run it in Ghostty (x-scheme-handler/terminal is
  # unset, so Terminal=true wouldn't work). Icon is Steam's BeamNG.drive one.
  xdg.desktopEntries.beammp-launcher = {
    name = "BeamMP";
    comment = "Launcher for the BeamMP mod for BeamNG.drive";
    exec = "${lib.getExe config.programs.ghostty.package} --title=BeamMP -e ${lib.getExe pkgs.beammp-launcher}";
    icon = "steam_icon_284160";
    categories = [ "Game" ];
  };

  # Sunshine runs as a user service (hosts/common/desktop/gaming.nix), started only to stream. Its own
  # entry starts a second, unprivileged server that fights the service for its ports; these drive
  # the service instead.
  xdg.desktopEntries."dev.lizardbyte.app.Sunshine" = {
    name = "Sunshine";
    comment = "Start the game stream host for Moonlight";
    exec = sunshine "start" "start" (notify "Streaming host is up");
    icon = "dev.lizardbyte.app.Sunshine";
    categories = [ "Game" ];
    actions.web-ui = {
      name = "Open Web UI";
      exec = sunshine "ui" "start" "exec ${pkgs.xdg-utils}/bin/xdg-open https://localhost:47990";
    };
  };
  xdg.desktopEntries.sunshine-stop = {
    name = "Stop Sunshine";
    comment = "Stop the game stream host";
    exec = sunshine "stop" "stop" (notify "Streaming host stopped");
    icon = "dev.lizardbyte.app.Sunshine";
    categories = [ "Game" ];
  };

  home.packages = with pkgs; [
    beammp-launcher
    heroic
    r2modman
    umu-launcher
    vulkan-tools
    wineWow64Packages.staging
    winetricks
  ];
}
