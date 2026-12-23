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
    "# Forgejo (fingerprint SHA256:drctSqQQ2plu5+OlaPDxLfze91cNo/tEmxEdWc/3KLs; its built-in SSH server offers RSA only)"
    "git.coredev.uk ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAACAQDEKVnjiP8BEouz6U25NoVaAOrkLFZZlYoLkPdhWlO6o+em1QCAMQlzWUsRF7XnjQz5arYT5aoknPYkFQvdI2w53aZ8/BEegKfbJlTqAdyzmLxdi8wkBMJAE/aQBJtQ/PI7b3jTDgZ7uI+Z0a32FC6lm23xPfT+b1Vi1qQwcTmEFRAIGzAN1pPHY/c625y7I+cu09jRA1PFdtjL7qq4x+DIDIIUVnhhRq8MsR4TKSOXePKsbDRriJyMreZgmP4iz1hIkQIW+boBoyLBx/vPv33IWfD1D12Eo2WUbIGTjAqaa+1cdmZGB/CExm8sfZBSf5ZPqxUUoDuP5Q8wHFCC3cFG6RILMMuYJgPzEsNjW/ypJV08bhLL4H1gbxQm2Ab89gJdfE/aYen5L13peD61S277ordm6a899LBjh1P088uPvnrQUZTuzHrXDWYx9OGAwGYMLuEmf2BClAAnTYTS3OnB72OTSWVXSYSo6hi0axjU01FC10IXiZm7E3BGFOp62jSRVCLrReb07gLjgSyRXRGcp/sQgd5pNsHO5ka0exU1Y4A6MW9Ifecn4ptyxaU3fIJJtqae/11zspfnlHLTrDzoIB8OCQMqlTF4Y4OTvXmXTZgNbnWzD9iHicLSUgfVYyHoLqXUm29D/9JKyVzDVfRm7+SY2TvFZCqaegGqvIr7XQ=="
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

      "aur.archlinux.org" = {
        User = "aur";
        HostName = "aur.archlinux.org";
      }
      // identity "aur";

      # At its UniFi address: only the home network's DNS knows the name. Host key checked under it.
      "atlas" = {
        HostName = "192.168.100.125";
        HostKeyAlias = "atlas";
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
