{
  lib,
  meta,
  pkgs,
  ...
}:
{
  # Determinate Nix manages the install (more resilient across macOS upgrades). Before the first
  # `darwin-rebuild switch`:
  #   curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install
  nix.enable = false;

  nix-homebrew = {
    enable = true;
    user = meta.username;
    autoMigrate = true;
    # Only casks: /opt/homebrew/bin is empty and `brew` is already on PATH.
    enableZshIntegration = false;
    # In the brew wrapper, so activation and manual use both skip analytics: `brew analytics off`
    # can't persist, nix-homebrew's stand-in repository has no .git/config to store it in.
    extraEnv.HOMEBREW_NO_ANALYTICS = "1";
  };

  # NixOS hosts' ripgrep, rsync and wget (hosts/common/base/packages.nix): macOS has no ripgrep or
  # wget, and its rsync is openrsync.
  environment.systemPackages = with pkgs; [
    ripgrep
    rsync
    wget
  ];

  # reattach: Touch ID inside zellij/tmux.
  security.pam.services.sudo_local = {
    touchIdAuth = true;
    reattach = true;
  };

  # Name used by `nh darwin switch`/darwin-rebuild to find darwinConfigurations.poseidon; the
  # computer name is what Finder, AirDrop and sharing show.
  networking = {
    hostName = meta.hostname;
    localHostName = meta.hostname;
    computerName = "Paul's MacBook Pro";
    applicationFirewall.enable = true;
  };

  # Remote Login is macOS's to toggle; keys only, as the NixOS hosts (hosts/common/services/openssh.nix).
  services.openssh.extraConfig = ''
    PasswordAuthentication no
    KbdInteractiveAuthentication no
    PermitRootLogin no
    AllowUsers ${meta.username}
  '';

  # nix-darwin's nh.clean, nix.gc and nix.optimise need nix.enable, which Determinate disables, and
  # Determinate's own collector only runs when the disk is nearly full and never drops generations.
  # This is nh.clean's daemon on Determinate's nix; `clean all` covers the user profiles too.
  # A named script rather than `command`, whose /bin/sh wrapper shows as "sh" in Login Items. That
  # wrapper waits for /nix to mount, which a weekly job doesn't need.
  launchd.daemons.nh-clean = {
    path = [
      "/nix/var/nix/profiles/default/bin"
      "/usr/bin"
      "/bin"
    ];
    serviceConfig = {
      ProgramArguments = [
        (lib.getExe (
          pkgs.writeShellScriptBin "nh-clean" ''
            exec ${lib.getExe pkgs.nh} clean all --keep 3 --keep-since 3d --optimise
          ''
        ))
      ];
      StartCalendarInterval = [
        {
          Weekday = 1;
          Hour = 12;
          Minute = 0;
        }
      ];
      WorkingDirectory = "/var/root";
      StandardOutPath = "/var/log/nh-clean.log";
      StandardErrorPath = "/var/log/nh-clean.log";
      LowPriorityIO = true;
      LowPriorityBackgroundIO = true;
      ProcessType = "Background";
    };
  };

  system.defaults = {
    finder = {
      AppleShowAllFiles = true;
      FXPreferredViewStyle = "Nlsv";
      FXRemoveOldTrashItems = true;
    };
    NSGlobalDomain = {
      AppleShowAllExtensions = true;
      AppleInterfaceStyle = "Dark";
    };
    dock = {
      show-recents = false;
      tilesize = 80;
      # Bottom left: display sleep.
      wvous-bl-corner = 10;
      persistent-apps =
        let
          hmApp = name: "${meta.homeDirectory}/Applications/Home Manager Apps/${name}.app";
        in
        [
          "/System/Applications/Apps.app"
          "/Applications/Safari.app"
          (hmApp "Zen Browser (Twilight)")
          (hmApp "Ghostty")
          "/System/Applications/Messages.app"
          "/System/Applications/Mail.app"
          "/Applications/Proton Mail.app"
          "/System/Applications/Maps.app"
          "/System/Applications/Photos.app"
          "/System/Applications/FaceTime.app"
          "/System/Applications/Phone.app"
          "/System/Applications/Reminders.app"
          "/System/Applications/TV.app"
          "/System/Applications/Music.app"
          "/Applications/Infuse.app"
          "/Applications/Discord.app"
          (hmApp "Paseo")
        ];
      persistent-others = [
        {
          folder = {
            path = "${meta.homeDirectory}/Downloads";
            arrangement = "date-added";
            displayas = "stack";
            showas = "fan";
          };
        }
      ];
    };
    screencapture.target = "clipboard";
    WindowManager.EnableTiledWindowMargins = false;
    SoftwareUpdate.AutomaticallyInstallMacOSUpdates = true;
    CustomUserPreferences = {
      # Don't reopen windows at login.
      "com.apple.loginwindow".TALLogoutSavesState = false;
      "com.apple.AdLib".allowApplePersonalizedAdvertising = false;
    };
  };

  # Home-manager's zsh runs compinit and sets the prompt. nix-darwin's compinit would share
  # ~/.zcompdump between /bin/zsh 5.9 and zellij's nix zsh 5.9.2, which rebuild it each time (~2s per window).
  programs.zsh = {
    enableGlobalCompInit = false;
    enableBashCompletion = false;
    promptInit = "";
  };

  # A fresh Xcode blocks every `brew` call until its license is accepted, failing `brew bundle`'s
  # cleanup; preActivation runs before Homebrew, so the switch after mas installs Xcode passes.
  # Xcode ships without the Metal compiler; it is a separate component download.
  system.activationScripts.preActivation.text = ''
    if [ -d /Applications/Xcode.app ]; then
      if [ "$(/usr/bin/xcode-select -p)" != /Applications/Xcode.app/Contents/Developer ]; then
        /usr/bin/xcode-select -s /Applications/Xcode.app
      fi
      if ! /usr/bin/xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1; then
        echo "accepting the Xcode license and running first launch..." >&2
        /usr/bin/xcodebuild -runFirstLaunch
      fi
      if ! /usr/bin/xcrun -sdk macosx metal --version >/dev/null 2>&1; then
        echo "downloading the Metal toolchain..." >&2
        /usr/bin/xcodebuild -downloadComponent metaltoolchain
      fi
    fi
  '';

  # Apps that self-update straight into /Applications go through Homebrew (split: darwin-apps.nix).
  homebrew = {
    enable = true;

    onActivation = {
      autoUpdate = false; # slow tap refresh on every rebuild
      upgrade = false;
      # Not "zap": that also deletes a dropped cask's ~/Library data (Proton Pass, Mail).
      cleanup = "uninstall";
    };

    casks = [
      "adobe-acrobat-reader"
      "discord"
      "proton-mail"
      "protonvpn"
      "proton-drive"
      "proton-pass"
      "mediamate"
      # Word, Excel, PowerPoint, Outlook and OneNote; the cask skips the updater and OneDrive.
      "microsoft-office"
      "microsoft-auto-update"
      "microsoft-teams"
      "onedrive"
      # Standalone variant; two tailscaleds (with services.tailscale) fight over tunnel and DNS.
      "tailscale-app"
    ];

    # Installed through pkgs.mas; App Store apps are never uninstalled when dropped.
    masApps = {
      "HP Smart" = 1474276998;
      Infuse = 1136220934;
      "Proton Pass for Safari" = 6502835663;
      Xcode = 497799835;
    };
  };
}
