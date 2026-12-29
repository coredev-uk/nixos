_: {
  # Custom packages from ../pkgs
  additions = final: _prev: import ../pkgs { pkgs = final; };

  # Patched/rebuilt nixpkgs packages; applied to every nixpkgs the flake uses (lib/helpers.nix).
  # Each needs a "why, and when to drop" comment and a machine-readable removal condition in
  # ./expiry.nix (a check fails without one).
  modifications = final: prev: {
    # Plezy on NVIDIA falls to an undescribed fp16 buffer; Hyprland composites it as linear light
    # (blown-out windowed video). Drop the fp16 tier (HDR is off). Drop when Plezy describes it.
    plezy = prev.plezy.overrideAttrs (old: {
      postPatch = (old.postPatch or "") + ''
        substituteInPlace linux/runner/mpv/wayland_video_surface.cc \
          --replace-fail '{{10, false}, {16, true}, {8, false}}' '{{10, false}, {8, false}}'
      '';
    });

    # nixpkgs pins 3.3.14 to pnpm 11.27.0, which it refuses to evaluate as insecure
    # (CVE-2026-151531), and 3.3.14 doesn't run when built with the fixed pnpm. Build nixpkgs
    # master's 3.4.4 (nixpkgs#607459) wherever the pin is still there. Drop once every nixpkgs has it.
    vue-language-server =
      if final.lib.functionArgs prev.vue-language-server.override ? pnpm_11_27_0 then
        (prev.vue-language-server.override { pnpm_11_27_0 = final.pnpm_11; }).overrideAttrs (
          finalAttrs: _: {
            version = "3.4.4";
            src = final.fetchFromGitHub {
              owner = "vuejs";
              repo = "language-tools";
              rev = "v${finalAttrs.version}";
              hash = "sha256-6B85Z10sqq7cdFg3WObweolqvWD9WRx9sI92tGXKJ/I=";
            };
            pnpmDeps = final.fetchPnpmDeps {
              inherit (finalAttrs) pname src version;
              pnpm = final.pnpm_11;
              fetcherVersion = 4;
              hash = "sha256-Yvgu0VuZLx5jgG6DgFwPMmki2MjlWHTS5I+XFkiceVM=";
            };
            preInstall = ''
              CI=true pnpm prune --prod
              find -type f \( -name "*.ts" ! -name "*.d.ts" -o -name "*.map" \) -exec rm -rf {} +
              # https://github.com/pnpm/pnpm/issues/3645
              find node_modules packages/language-server/node_modules -xtype l -delete
            '';
          }
        )
      else
        prev.vue-language-server;

    # devenv 2.4.0 bundles a Nix 2.35 fork but packages it as nixpkgs' git Nix, now on libgit2 2,
    # which 2.35 doesn't compile against. Package it as 2.35 (nixpkgs#607650). Drop once every
    # nixpkgs has that fix.
    devenv = prev.devenv.override {
      nixVersions = final.nixVersions // {
        nixComponents_git = final.nixVersions.nixComponents_2_35;
      };
    };

    # zig 0.16 (devenv's libghostty-vt) doesn't compile on macOS with Clang 23, which made a
    # pointer type warning an error. nixpkgs' own fix (df2d8721f434), only where it is missing.
    # Drop once nixos-unstable has it.
    zig_0_16 =
      let
        inherit (final) lib stdenv;
        flag = lib.cmakeFeature "CMAKE_C_FLAGS" "-Wno-error=incompatible-pointer-types";
      in
      if
        stdenv.hostPlatform.isDarwin
        && lib.versionAtLeast stdenv.cc.version "23"
        && !lib.elem flag prev.zig_0_16.cmakeFlags
      then
        prev.zig_0_16.overrideAttrs (old: {
          cmakeFlags = old.cmakeFlags ++ [ flag ];
        })
      else
        prev.zig_0_16;

    # nh's build monitor (the vendored rom crate) reports Determinate Nix's own log record types,
    # named activities (10113) and results (10114), as unsupported on every build. Skip those two
    # quietly; other unknown types still report. Only macOS runs Determinate. Upstream declined it
    # (manic-systems/rom#115, #127). Drop when rom ignores them itself.
    nh =
      if final.stdenv.hostPlatform.isDarwin then
        prev.nh.overrideAttrs (old: {
          postPatch = (old.postPatch or "") + ''
            substituteInPlace "$cargoDepsCopy"/source-registry-0/rom-*/src/monitor.rs \
              --replace-fail 'if self.reported_unsupported.contains(&record) {' \
                'if matches!(record.kind, Some(10113 | 10114)) || self.reported_unsupported.contains(&record) {'
          '';
        })
      else
        prev.nh;

    # Launcher spawns BeamNG natively and needs a full FHS lib set (steam-run's lacks CEF deps).
    # Runs from its own XDG_DATA_HOME dir (writes cfg/logs/mods to cwd), under GameMode + MangoHud
    # (neither automatic); the game inherits their LD_PRELOAD/MANGOHUD. Drop when nixpkgs' launcher
    # runs on NixOS as is.
    beammp-launcher =
      let
        steam-run =
          (final.steam.override {
            extraPkgs = p: [
              p.at-spi2-core
              p.libxcomposite
              p.nspr
              p.nss
            ];
          }).run;
      in
      final.writeShellScriptBin "BeamMP-Launcher" ''
        dir="''${XDG_DATA_HOME:-$HOME/.local/share}/BeamMP-Launcher"
        mkdir -p "$dir"
        cd "$dir"
        exec ${steam-run}/bin/steam-run ${final.gamemode}/bin/gamemoderun \
          ${final.mangohud}/bin/mangohud ${prev.beammp-launcher}/bin/BeamMP-Launcher "$@"
      '';

    # Chromecast casting: the TV lags up to ~8 s with x264's 250-frame keyframe interval. Override
    # the "Zero Latency" preset (1 s keyframes, more bitrate) via GST_PRESET_PATH for this app only.
    # Drop when the app's own preset has short keyframes.
    gnome-network-displays =
      let
        presets = final.runCommand "gnome-network-displays-presets" { } ''
          mkdir $out
          substitute ${final.gst_all_1.gst-plugins-ugly}/share/gstreamer-1.0/presets/GstX264Enc.prs \
            $out/GstX264Enc.prs \
            --replace-fail $'[Zero Latency]\ntune=zerolatency' $'[Zero Latency]\ntune=zerolatency\nkey-int-max=30\nbitrate=6000'
        '';
      in
      final.symlinkJoin {
        name = "gnome-network-displays";
        paths = [ prev.gnome-network-displays ];
        nativeBuildInputs = [ final.makeWrapper ];
        postBuild = ''
          for bin in $out/bin/*; do
            wrapProgram "$bin" --set GST_PRESET_PATH ${presets}
          done
        '';
      };

    # The two below only serve the lock/greeter wallpaper clip (quickshell/video.nix); separate
    # names rather than replacing the system packages.

    # Qt's VA-API path copied every frame via CPU on NVIDIA (composed layers are refused). Enable
    # Qt's separate-layers path and import planes with the driver's formats (RG88/RG1616, not
    # GR88/GR1616). Drop when upstream Qt does this.
    qtmultimedia-vaapi-layers = prev.qt6.qtmultimedia.overrideAttrs (old: {
      postPatch = (old.postPatch or "") + ''
        substituteInPlace src/plugins/multimedia/ffmpeg/qffmpeghwaccel_vaapi.cpp \
          --replace-fail "constexpr bool VAExportUseLayers = false;" \
            "constexpr bool VAExportUseLayers = true;" \
          --replace-fail "planes[i].drmFormat = drm_formats[i];" \
            "planes[i].drmFormat = VAExportUseLayers ? DRMFormat(prime.layers[i].drm_format) : drm_formats[i];" \
          --replace-fail "if (prime.layers[i].drm_format != quint32(drm_formats[i])) {" \
            "if (false) {"
      '';
    });

    # master build: up to 0.0.18 the 16-slot decoded-frame queue could wrap and hang vaSyncSurface
    # (lock screen froze). Fixed in upstream #465. Drop for nixpkgs' once a release has it.
    nvidia-vaapi-driver-git = prev.nvidia-vaapi-driver.overrideAttrs {
      version = "0.0.18-unstable-2026-10-11";
      src = final.fetchFromGitHub {
        owner = "elFarto";
        repo = "nvidia-vaapi-driver";
        rev = "443050726fdb30888a2ced1cea1c5d036ea3b15c";
        hash = "sha256-E2c4Hn4A0Vx3lcmP/Ms7FHEtxsDcxhCmcVFvct1Uv+0=";
      };
    };

    # xdph can't change what a running screen share shows; the patch adds
    # uk.coredev.xdph.ScreenCast.SwitchSource on /org/freedesktop/portal/desktop, which re-runs the
    # picker and points every active share at the choice (the bar's screen-share glyph calls it,
    # quickshell services/Privacy.qml). Drop when xdph can switch a running share's source.
    xdg-desktop-portal-hyprland = prev.xdg-desktop-portal-hyprland.overrideAttrs (old: {
      patches = (old.patches or [ ]) ++ [ ./xdph-switch-source.patch ];
    });
  };
}
