{
  pkgs,
  meta,
  lib,
  ...
}:

let
  fullKnownHostsContent = pkgs.lib.strings.concatLines [
    "# SSH Known Hosts File managed by NixOS Home Manager"
    "# GitHub"
    "github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl"
    ""
    "# BitBucket"
    "bitbucket.org ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIazEu89wgQZ4bqs3d63QSMzYVa0MuJ2e2gKTKqu+UUO"
    ""
    "# AUR (fingerprint SHA256:RFzBCUItH9LZS0cKB5UE6ceAYhBD5C8GeOBip8Z11+4, from aur.archlinux.org)"
    "aur.archlinux.org ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEuBKrPzbawxA/k2g6NcyV5jmqwJ2s+zpgZGZ7tpLIcN"
    ""
    "# iris (its /etc/ssh/ssh_host_ed25519_key.pub; HostKeyAlias below)"
    "iris ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKgVQMU9kTBI5NLJ+uWxFDa6mAfygBMPD7IBnoW7iJCt"
    ""
    "# atlas (its /etc/ssh/ssh_host_ed25519_key.pub)"
    "atlas ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOSWafFdU4bGttTPya205vZdasfISB9uv8v34syjjkPr"
    ""
    "# hermes (its /etc/ssh/ssh_host_ed25519_key.pub; HostKeyAlias below)"
    "hermes ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJzc+SJiZZ+TRt2BeVumrUw8dodC3BzYH62A27dVYXge"
    ""
    "# poseidon (its /etc/ssh/ssh_host_ed25519_key.pub; HostKeyAlias below)"
    "poseidon ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEzapsOgR8u9uL2zT4hsOVxFbkPFK8cY8gwQzXn47geZ"
  ];

  # Proton Pass desktop app's SSH agent (Settings → SSH agent), same path on Linux and macOS.
  # Linux: started by the session (desktop/hyprland); macOS: enable "Start at login"; WSL: bridged
  # by home/common/wsl.nix.
  agentSocket = "${meta.homeDirectory}/.ssh/proton-pass-ssh-agent.sock";
  SSH_AUTH_SOCK = agentSocket;
  IdentityAgent = agentSocket;

  # Public halves of the agent's keys (`ssh-add -L`); IdentitiesOnly offers only the matching one.
  publicKeys = {
    github = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINQpQFDxvGq+x6sHldr81kFtftS6KFEzbOtoRKKTXFR7 GitHub";
    bitbucket = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIdMAFq7cpWew49M/6U6en4t9NEy4vm12YHMHUYXC8VY BitBucket";
    aur = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBPtuX2qOFQUxuH9wR/ZavxkjCherF9sKQJb1yYML21i AUR";
    # Its authorized key (hosts/common/users/paul/default.nix).
    atlas = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFkaCsF9IeeIU3ScdvVlUMfWw6Km4i6uImVoUfZWB2vq paul@atlas";
  };
  identity = name: {
    IdentityFile = "~/.ssh/${name}.pub";
    IdentitiesOnly = "yes";
  };
in
{
  home.file = {
    ".ssh/common_hosts".text = fullKnownHostsContent;
  }
  // lib.mapAttrs' (
    name: key: lib.nameValuePair ".ssh/${name}.pub" { text = key + "\n"; }
  ) publicKeys;

  home.sessionVariables = {
    inherit SSH_AUTH_SOCK;
  };

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    # Apple's ssh has no FIDO2 support, which the YubiKey keys below need.
    package = lib.mkIf meta.isDarwin pkgs.openssh;

    settings = {
      "*" = {
        inherit IdentityAgent;
        UserKnownHostsFile = "~/.ssh/common_hosts ~/.ssh/known_hosts";
        ControlMaster = "auto";
        ControlPath = "~/.ssh/cm-%C";
        ControlPersist = "10m";
        ServerAliveInterval = 30;
      };

      "github.com" = {
        HostName = "github.com";
        User = "git";
      }
      // identity "github";

      "bitbucket.org" = {
        User = "git";
        HostName = "bitbucket.org";
      }
      // identity "bitbucket";

      "aur.archlinux.org" = {
        User = "aur";
        HostName = "aur.archlinux.org";
      }
      // identity "aur";

      "atlas" = {
        User = meta.username;
      }
      // identity "atlas";

      # The Raspberry Pi on the IoT VLAN (hosts/hermes), at its fixed UniFi address. The host key
      # is checked under its name, so the address can change. Same login key as atlas
      # (hosts/common/users/paul).
      "hermes" = {
        HostName = "192.168.130.15";
        HostKeyAlias = "hermes";
        User = meta.username;
      }
      // identity "atlas";

      # The Mac (hosts/poseidon), over mDNS; bare `poseidon` has no DNS record. Host key checked
      # under its name, as hermes. Logs in with the key in hosts/poseidon/boot.nix.
      "poseidon" = {
        HostName = "poseidon.local";
        HostKeyAlias = "poseidon";
        User = meta.username;
      }
      // identity "github";

      # The Oracle Cloud VM running Headscale (hosts/iris), at its reserved IP behind hs.hera.ac.
      # Both names, so home-ops' `just headscale` recipes (paul@hs.hera.ac) match too; host key checked
      # under its name, as hermes. Same login key as atlas (hosts/common/users/paul).
      "iris hs.hera.ac" = {
        HostName = "hs.hera.ac";
        HostKeyAlias = "iris";
        User = meta.username;
      }
      // identity "atlas";
    }
    # Forgejo: the YubiKeys' resident FIDO2 keys, primary then backup. The files are key handles;
    # on a new machine, `ssh-keygen -K` with each YubiKey in and rename the result to these paths
    # (or copy them over). A touch per connection, held open for a working session. Not under
    # WSL, which has no USB: athena logs in with the agent's keys.
    // lib.optionalAttrs (!meta.isWSL) {
      "git.coredev.uk" = {
        HostName = "git.coredev.uk";
        User = "git";
        IdentityFile = [
          "~/.ssh/id_ed25519_sk_forgejo"
          "~/.ssh/id_ed25519_sk_forgejo_backup"
        ];
        IdentitiesOnly = "yes";
        ControlPersist = "8h";
      };
    };
  };
}
