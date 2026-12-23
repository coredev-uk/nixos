{
  config,
  lib,
  pkgs,
  meta,
  ...
}:
let
  jq = lib.getExe pkgs.jq;

  # Only atlas runs agents on its own daemon; other hosts use the cluster environments alone.
  localDaemon = meta.hostname == "atlas";

  appDir =
    if meta.isDarwin then
      "${config.home.homeDirectory}/Library/Application Support/Paseo"
    else
      "${config.xdg.configHome}/Paseo";

  # Nix owns the app, so it can't update itself.
  desktopSettings = {
    version = 1;
    settings = {
      updates.mode = "off";
      daemon = {
        manageBuiltInDaemon = localDaemon;
        keepRunningAfterQuit = false;
      };
    };
  };

  # The cluster's providers, metadata style and profiles (home-ops containers/paseo/config.json),
  # without its plugins and worktree root, which point into the image and its volumes. The
  # desktop's daemon also offers Paseo's mock providers, off here too.
  daemonConfig = {
    version = 1;
    agents = {
      providers = {
        omp.enabled = true;
      }
      //
        lib.genAttrs
          [
            "claude"
            "codex"
            "copilot"
            "opencode"
            "pi"
            "antigravity"
            "muse"
            "mock"
            "mock-slow"
          ]
          (_: {
            enabled = false;
          });
      metadataGeneration = {
        providers = [
          {
            provider = "omp";
            model = "anthropic/claude-haiku-5-5";
            thinkingOptionId = "off";
          }
        ];
        instructions = "Titles and commit messages are Conventional Commits: type(scope): subject, where type is one of feat, fix, perf, refactor, docs, test, build, ci, chore or revert and the scope is optional and lowercase. The subject states the behaviour a user or operator sees, in plain words, not how the code does it: the pull request title becomes the squash-merge commit and the changelog line. Branch names are <type>/<short-slug>. Pull request bodies have the sections What, Why, Evidence, Tests, Docs and Left; Tests lists the commands run and their results, Left what is not done. Write British English. Never include names, email addresses or other personal data.";
      };
    };
    daemon.agentProfiles = [
      {
        id = "plan";
        name = "Plan";
        provider = "omp";
        model = "anthropic/claude-opus-5-6";
        modeId = "ask";
        thinkingOptionId = "high";
        notes = "Investigates and writes a plan for the operator to approve before anything changes; every write and command asks first.";
        systemPrompt = "Plan before you change anything. Read the code and the repository's AGENTS.md, then write the plan: what changes and why, the files each part touches, the interfaces between them, the checks you will run and the risks. Then stop: change files only after the operator approves or edits the plan.";
      }
      {
        id = "review";
        name = "Review";
        provider = "omp";
        model = "anthropic/claude-opus-5-6";
        modeId = "write";
        thinkingOptionId = "high";
        notes = "Reviews a branch or pull request against the repository's AGENTS.md and runs its checks; file writes ask first. Reports findings, never pushes or merges.";
        systemPrompt = "You review; you do not author. Read the diff of this workspace's branch against its base, or of the pull request named in the prompt, with the repository's AGENTS.md and the code it touches, and run the repository's checks. Report findings by severity, each with file and line, the evidence and a suggested fix. Never commit, push, post on GitHub or merge.";
      }
      {
        id = "quick";
        name = "Quick";
        provider = "omp";
        model = "anthropic/claude-sonnet-5-6";
        modeId = "full";
        thinkingOptionId = "low";
        notes = "Small, obvious changes: a typo, a one-line fix, a version bump.";
      }
    ];
  };

  # Paseo rewrites both files, so the managed keys are merged over what it wrote (arrays replace).
  merge =
    file: value:
    let
      managed = pkgs.writeText "paseo.json" (builtins.toJSON value);
    in
    ''
      file=${lib.escapeShellArg file}
      run mkdir -p "$(dirname "$file")"
      tmp=$(mktemp)
      ${jq} -s '.[0] * .[1]' "$file" ${managed} >"$tmp" 2>/dev/null || cp ${managed} "$tmp"
      run install -m 600 "$tmp" "$file"
      rm -f "$tmp"
    '';

  # What agents under atlas's daemon use for sona-rs in place of the user's identity and YubiKey:
  # bot-cliffe, as in the cluster. Its access token is in tea's config below, written once by hand
  # (README.md, "Agents on atlas"). Other repositories stay the user's: the token can write to them
  # all, so each one the bot takes on is added here on purpose.
  botTea = pkgs.writeShellScriptBin "tea" ''
    XDG_CONFIG_HOME=${lib.escapeShellArg "${config.xdg.stateHome}/paseo"} exec ${lib.getExe pkgs.tea} "$@"
  '';
  botRepository = "ssh://git@git.coredev.uk/coredev/sona-rs.git";
  botGitConfig = pkgs.writeText "paseo-gitconfig" ''
    [include]
      path = ~/.config/git/config
      path = ~/.gitconfig
    [url "https://git.coredev.uk/coredev/sona-rs.git"]
      insteadOf = ${botRepository}
    [credential "https://git.coredev.uk"]
      helper =
      helper = !${lib.getExe botTea} login helper
    [includeIf "hasconfig:remote.*.url:${botRepository}"]
      path = ${pkgs.writeText "paseo-gitconfig-bot" ''
        [user]
          name = bot-cliffe
          email = bot-cliffe@noreply.git.coredev.uk
        [commit]
          gpgSign = false
        [tag]
          gpgSign = false
      ''}
  '';
in
{
  # Paseo's desktop app and `paseo` CLI, for the cluster's Paseo environments
  # (paseo-hyperion-0/-2.hera.ac; home-ops kubernetes/apps/paseo, docs/paseo.md). In the app, add
  # each as a direct connection: the host, port 443, SSL on, and the password from
  # op://Kubernetes/paseo/PASEO_PASSWORD; away from home, over Headscale. The CLI takes
  # `--host wss://paseo-hyperion-0.hera.ac:443` with the password in PASEO_PASSWORD. Client and
  # daemon keep the protocol compatible across versions, so nixpkgs' build may trail the cluster.
  # Hosts, theme and fonts live in the app's own storage, not here.
  home.packages = [
    pkgs.paseo-desktop
    pkgs.paseo
  ];

  # atlas's daemon runs without the app, from boot (the user lingers), so agents carry on while
  # nobody is signed in; the app uses it and leaves it running. It listens on loopback only: from
  # another machine, add atlas in the app as Remote SSH, `ssh://atlas`.
  systemd.user.services.paseo = lib.mkIf localDaemon {
    Unit = {
      Description = "Paseo daemon";
      # A restart ends every running agent: a new version waits for a reboot, or for
      # `systemctl --user restart paseo`.
      X-SwitchMethod = "keep-old";
    };
    Install.WantedBy = [ "default.target" ];
    Service = {
      # A login shell: agents need the PATH and variables a terminal has.
      Environment = [ "GIT_CONFIG_GLOBAL=${botGitConfig}" ];
      ExecStart = "${lib.getExe pkgs.zsh} -lc 'PATH=${botTea}/bin:$$PATH exec ${lib.getExe' pkgs.paseo "paseo"} daemon run'";
      Restart = "on-failure";
      RestartSec = 3;
      # Out of memory, an agent's build is killed alone, not every agent with it.
      OOMPolicy = "continue";
    };
  };

  home.activation.paseo = lib.hm.dag.entryAfter [ "writeBoundary" ] (
    merge "${appDir}/desktop-settings.json" desktopSettings
    + lib.optionalString localDaemon (
      merge "${config.home.homeDirectory}/.paseo/config.json" daemonConfig
    )
  );
}
