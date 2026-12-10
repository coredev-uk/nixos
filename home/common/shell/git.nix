_:
let
  # Proton Pass's "Git Signing" key (Development vault), served by its agent (ssh.nix).
  signingKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIs5jTDU4NDhJA5d/oc16EuhGPifG0zm5x01IDfr8zSa";
in
{
  # The GitHub key signed everything before; listed so that history still verifies.
  home.file.".config/git/allowed_signers".text = ''
    core@coredev.uk ${signingKey}
    core@coredev.uk ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINQpQFDxvGq+x6sHldr81kFtftS6KFEzbOtoRKKTXFR7
  '';

  programs.gh = {
    enable = true;
    # All GitHub URLs are rewritten to SSH.
    gitCredentialHelper.enable = false;
    settings = {
      git_protocol = "ssh";
      aliases.co = "pr checkout";
    };
  };

  # External diff tool.
  programs.difftastic = {
    enable = true;
    git.enable = true;
  };

  programs.git = {
    enable = true;

    settings = {
      user = {
        name = "Paul";
        email = "core@coredev.uk";
        inherit signingKey;
      };

      alias = {
        lg = "log --color --graph --pretty=format:'%Cred%h%Creset -%C(yellow)%d%Creset %s %Cgreen(%cr) %C(bold blue)<%an>%Creset' --abbrev-commit";
      };

      core = {
        editor = "nvim";
        whitespace = "fix,-indent-with-non-tab,trailing-space,cr-at-eol";
      };

      url."ssh://git@github.com/".insteadOf = "https://github.com/";

      url."ssh://git@gitlab.com/".insteadOf = "https://gitlab.com/";

      rerere = {
        enabled = 1;
        autoupdate = 1;
      };

      push.autoSetupRemote = true;
      fetch.prune = true;
      rebase = {
        autoStash = true;
        autoSquash = true;
      };
      merge.conflictStyle = "zdiff3";
      diff.algorithm = "histogram";
      help.autocorrect = "prompt";
      tag.sort = "version:refname";
      column.ui = "auto";

      branch.sort = "-committerdate";

      pull.rebase = false;

      init.defaultBranch = "main";

      commit.gpgSign = true;

      tag.gpgSign = true;

      gpg = {
        format = "ssh";
        ssh.allowedSignersFile = "~/.config/git/allowed_signers";
      };

    };

    ignores = [
      ".vscode"
      ".npm"
      # Anchored so nested dirs of the same name stay visible.
      "/.cache"
      "/.icons"
      "/.mozilla"
      "/.local"
      "/.electron-gyp"
      ".idea"
      ".DS_Store"

      # Application Development
      "node_modules"
      "/dist"
      "yarn-error.log"
      ".yarnclean"

      # Stuff
      "doc/tags"
      "*.vim-flavor"
      "*.swp"
      "/vendor"
    ];
  };
}
