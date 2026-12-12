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
    modelRoles = {
      default = "anthropic/claude-opus-5-5";
      plan = "anthropic/claude-opus-5-5:high";
      slow = "anthropic/claude-opus-5-5:max";
      task = "anthropic/claude-sonnet-5-5";
      smol = "anthropic/claude-haiku-5-5";
      commit = "anthropic/claude-haiku-5-5";
    };
    task = {
      showResolvedModelBadge = true;
      agentModelOverrides = {
        task = "@task";
        sonic = "@smol";
        scout = "anthropic/claude-sonnet-5-5";
        reviewer = "@slow";
        security-reviewer = "anthropic/claude-opus-5-5:high";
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
in
{
  # https://omp.sh
  home.packages = [ omp ];
}
