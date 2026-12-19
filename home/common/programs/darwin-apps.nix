{ lib, ... }:
{
  # Vicinae takes Cmd+Space: disable Spotlight hotkeys 64 (Cmd+Space) and 65 (Cmd+Option+Space).
  # dict-add rather than targets.darwin.defaults, which would replace AppleSymbolicHotKeys whole
  # and re-enable other hotkeys. Spotlight's index stays for Vicinae's file search.
  home.activation.spotlightHotkeys = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    for entry in "64 32 49 1048576" "65 32 49 1572864"; do
      set -- $entry
      run /usr/bin/defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add "$1" \
        "<dict><key>enabled</key><false/><key>value</key><dict><key>parameters</key><array><integer>$2</integer><integer>$3</integer><integer>$4</integer></array><key>type</key><string>standard</string></dict></dict>"
    done
    run /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u
  '';

  targets.darwin.defaults = {
    # Spotlight's menu bar icon.
    "com.apple.Spotlight"."NSStatusItem VisibleCC Item-0" = false;

    # Tailscale (standalone): Headscale login via system policy, no manual login-server step. Its
    # own updater, as the cask is never upgraded (onActivation.upgrade is off), and start at login
    # (its SMAppService fix, 1.106.3+).
    "io.tailscale.ipn.macsys" = {
      LoginURL = "https://hs.hera.ac";
      SUEnableAutomaticChecks = true;
      SUAutomaticallyUpdate = true;
      TailscaleStartOnLogin = true;
    };
    # MediaMate's Sparkle updater, for the same reason.
    "com.tweety.MediaMate" = {
      SUEnableAutomaticChecks = true;
      SUAutomaticallyUpdate = true;
    };
  };
}
