{
  pkgs,
  lib,
  inputs,
  meta,
  ...
}:
let
  skills = import ./skills.nix { inherit pkgs lib inputs; };

  # Read-only overlay via PI_CONFIG_FILES instead of a writable ~/.omp/agent/config.yml, which
  # a declarative copy would overwrite each switch, dropping omp's own writes (setupVersion, UI
  # settings).
  ompConfig = (pkgs.formats.yaml { }).generate "omp-config.yml" {
    # Nerd Font glyphs (Symbols Nerd Font, installed with Ghostty).
    symbolPreset = "nerd";
    composer.shape = "box";
    # Ghostty <= 1.4.0 answers the colour-scheme query (CSI ?996n) with "light" unless its theme
    # is a light:/dark: pair (ghostty-org/ghostty#13604), and omp >= 19.2 trusts that over the
    # dark background, so a light mapping drew dark text on Meridian. Meridian is dark only.
    theme = {
      dark = "titanium";
      light = "titanium";
    };
    retry = {
      waitForUsageReset = true;
    };
    # Pinned by nixpkgs: an update notice can't be acted on, and the check costs a request per start.
    startup.checkUpdate = false;
    # Hold Space to dictate (sent on release). The model (fluid-speech-pro) downloads into
    # ~/.omp/agent on first use or `omp setup speech`.
    stt = {
      enabled = true;
      submitTrigger = "release";
    };
    modelRoles = {
      default = "anthropic/claude-opus-5-6";
      plan = "anthropic/claude-opus-5-6:high";
      slow = "anthropic/claude-opus-5-6:max";
      task = "anthropic/claude-sonnet-5-6";
      smol = "anthropic/claude-haiku-5-5";
      commit = "anthropic/claude-haiku-5-5";
    };
    task = {
      showResolvedModelBadge = true;
      agentModelOverrides = {
        task = "@task";
        sonic = "@smol";
        scout = "anthropic/claude-sonnet-5-6";
        reviewer = "@slow";
        security-reviewer = "anthropic/claude-opus-5-6:high";
        decision-analyst = "anthropic/claude-fable-5-2:high";
      };
    };
    # Read from the store.
    skills.customDirectories = [ "${skills}" ];
  };

  # Desktop (Linux) only: nixpkgs' Chromium is Linux-only, and macOS runs Puppeteer's download.
  chromium = lib.getExe pkgs.chromium;

  # From nixpkgs, which cache.nixos.org has built; omp's flake builds from source.
  #
  # Prefix PI_CONFIG_FILES so the environment's still layers on top. LD_LIBRARY_PATH unset: a
  # devenv shell's newer-glibc libs break omp's WebKit host and Nix's Chromium (`GLIBC_2.43' not
  # found`); `devenv shell --` restores it for project commands. Node is appended for the skills'
  # scripts, so a project's own node still wins.
  wrapperArgs = [
    "--prefix"
    "PI_CONFIG_FILES"
    ":"
    "${ompConfig}"
    "--unset"
    "LD_LIBRARY_PATH"
    "--suffix"
    "PATH"
    ":"
    "${pkgs.nodejs}/bin"
  ]
  ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
    # The speech workers' prebuilt sherpa-onnx/onnxruntime addons dlopen libstdc++, which NixOS
    # has no FHS path for; omp adds this to LD_LIBRARY_PATH for those workers only.
    "--set-default"
    "OMP_NATIVE_LIBRARY_PATH"
    (lib.makeLibraryPath [ pkgs.stdenv.cc.cc.lib ])
  ]
  ++ lib.optionals meta.isDesktop [
    # omp's browser tool; without it omp downloads its own Chrome into ~/.omp/puppeteer.
    "--set-default"
    "PUPPETEER_EXECUTABLE_PATH"
    chromium
    # Taste-skill's inspector otherwise only looks in FHS paths.
    "--set-default"
    "CHROME_PATH"
    chromium
  ];
  omp = pkgs.symlinkJoin {
    inherit (pkgs.omp) name;
    paths = [ pkgs.omp ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/omp ${lib.escapeShellArgs wrapperArgs}
    '';
  };

  # omp never deletes sessions itself: `omp gc` only gzips cold transcripts and leaves their
  # artifact trees (subagents, tool output), which are the bulk, and `gc.autoCompress` is
  # APFS/NTFS only. Sessions idle this long go, along with everything that references them.
  retainDays = 14;

  ompPrune = pkgs.writeShellApplication {
    name = "omp-prune";
    runtimeInputs = [
      omp
    ]
    ++ (with pkgs; [
      coreutils
      findutils
      gnugrep
      gnused
      lsof
    ]);
    text = ''
      sessions="$HOME/.omp/agent/sessions"
      minutes=${toString (retainDays * 24 * 60)}
      [[ -d $sessions ]] || exit 0

      # A running omp holds its transcripts open, so a session left open in a terminal survives
      # however long it idles. Keyed `<project>/<session>` for subagent transcripts too.
      open=$(lsof -nP -Fn -u "$(id -u)" 2>/dev/null \
        | sed -n "s|^n$sessions/||p" | cut -d/ -f1-2 | sed 's/\.jsonl$//' | sort -u) || true

      # A session is its transcript, artifact tree and lock; the newest write among them counts.
      files() { printf '%s\n' "$1.jsonl" "$1" "''${1%/*}/.''${1##*/}.jsonl.lock.os"; }
      stale() {
        local f
        while IFS= read -r f; do
          [[ -e $f && -n $(find "$f" -mmin -"$minutes" -print -quit) ]] && return 1
        done < <(files "$1")
        ! grep -qxF -- "''${1#"$sessions"/}" <<<"$open"
      }

      pruned=0
      # Includes the leftovers of a partly deleted session: a lone artifact tree or lock.
      while IFS= read -r session; do
        stale "$session" || continue
        files "$session" | xargs -d '\n' rm -rf --
        pruned=$((pruned + 1))
      done < <(find "$sessions" -mindepth 2 -maxdepth 2 \
        \( -name '*.jsonl' -o -name '.*.jsonl.lock.os' -o -type d \) \
        | sed 's|/\.\([^/]*\)\.jsonl\.lock\.os$|/\1|; s/\.jsonl$//' | sort -u)

      find "$sessions" -mindepth 1 -maxdepth 1 -type d -empty -delete
      echo "pruned $pruned sessions idle over ${toString retainDays} days"

      # After the prune, so blobs only the pruned sessions referenced are swept in the same run.
      omp gc --apply --blobs --wal --stale
    '';
  };
in
{
  # https://omp.sh
  home.packages = [
    omp
    ompPrune
  ];

  # Global task agents; a project's .omp/agents/<name>.md wins over the same name here. Models are
  # in task.agentModelOverrides above.
  home.file.".omp/agent/agents/decision-analyst.md".source = ./agents/decision-analyst.md;

  systemd.user = lib.mkIf (!meta.isDarwin) {
    services.omp-prune = {
      Unit.Description = "Delete omp sessions idle over ${toString retainDays} days";
      Service = {
        Type = "oneshot";
        ExecStart = lib.getExe ompPrune;
        Nice = 19;
        CPUSchedulingPolicy = "idle";
        IOSchedulingClass = "idle";
      };
    };
    timers.omp-prune = {
      Unit.Description = "Delete omp sessions idle over ${toString retainDays} days, daily";
      # Persistent: a day the machine was off runs at the next boot.
      Timer = {
        OnCalendar = "daily";
        Persistent = true;
      };
      Install.WantedBy = [ "timers.target" ];
    };
  };

  launchd.agents.omp-prune = lib.mkIf meta.isDarwin {
    enable = true;
    # Shows as "omp-prune", not "sh", in Login Items. Only for scheduled jobs: agents that start at
    # login can beat the /nix mount.
    waitForNixStore = false;
    config = {
      ProgramArguments = [ (lib.getExe ompPrune) ];
      # launchd runs a calendar job missed while asleep on wake.
      StartCalendarInterval = [
        {
          Hour = 4;
          Minute = 0;
        }
      ];
      ProcessType = "Background";
      LowPriorityIO = true;
    };
  };
}
