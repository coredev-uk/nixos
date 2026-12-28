> [!WARNING]
> This repository has moved to **[git.coredev.uk/coredev/nixos](https://git.coredev.uk/coredev/nixos)**. GitHub is a read-only mirror.

<img src="assets/logo.svg" alt="" width="100" align="left">

### NixOS Configuration

[![Flake Checks](https://git.coredev.uk/coredev/nixos/actions/workflows/nix-check.yml/badge.svg?branch=main)](https://git.coredev.uk/coredev/nixos/actions?workflow=nix-check.yml)
[![Hosts](https://git.coredev.uk/coredev/nixos/actions/workflows/hosts.yml/badge.svg?branch=main)](https://git.coredev.uk/coredev/nixos/actions?workflow=hosts.yml)
[![Last commit](https://img.shields.io/gitea/last-commit/coredev/nixos?gitea_url=https%3A%2F%2Fgit.coredev.uk)](https://git.coredev.uk/coredev/nixos/commits/branch/main)

Core's Nix flake for NixOS and macOS: one configuration per machine, from disk layout to desktop.

The repository lives on [git.coredev.uk](https://git.coredev.uk/coredev/nixos); this GitHub copy is a read-only mirror, which also builds `poseidon` (macOS) and `hermes` (arm64), the two hosts that need GitHub's runners.

[Hosts](#hosts) •
[Bootstrap](#bootstrap) •
[Write-up](https://coredev.uk/projects/nixos-configuration/) •
[Binary cache](https://git.coredev.uk/coredev/home-ops/src/branch/main/docs/nix-cache.md)

<br clear="left">

<img src="assets/atlas.webp" alt="The atlas desktop on Hyprland with its Quickshell bar: on the left, fastfetch showing NixOS 26.11 on an AMD Ryzen 7 3700X and an RTX 3080, above the flake's git log of pull requests; on the right, flake.nix open in Neovim at nixosConfigurations, with atlas, athena, hermes and iris.">

## Hosts

<details>
<summary>Machines this flake configures</summary>

|  Hostname  |         OS          |     Device      |    WM    | Status  |
| :--------: | :-----------------: | :-------------: | :------: | :-----: |
|  `atlas`   |        NixOS        |     Desktop     | Hyprland | Working |
| `poseidon` | macOS (nix-darwin)  |     Laptop      |   N/A    | Working |
|  `athena`  | Windows + NixOS-WSL |     Desktop     |   N/A    | Working |
|  `hermes`  |        NixOS        | Raspberry Pi 4  |   N/A    |   New   |
|   `iris`   |        NixOS        | Oracle Cloud VM |   N/A    |   New   |

</details>

<details>
<summary>Where things live</summary>

| Path                           | Holds                                                                                                                |
| :----------------------------- | :------------------------------------------------------------------------------------------------------------------- |
| `flake.nix`, `lib/helpers.nix` | Inputs, and the `mkHost`/`mkHome`/`mkDarwin` helpers every machine is built with                                     |
| `lib/`                         | Data both sides read: `theme` (the `theme` module argument), `monitors.nix` (`meta.monitors`), `location.nix`        |
| `hosts/<host>/`                | One machine's system: `boot.nix`, `hardware.nix`, `extra.nix`                                                        |
| `hosts/common/`                | System modules the hosts share (base, desktop, hardware, services, users)                                            |
| `home/common/`                 | Home Manager: `shell` and `dev` everywhere, `desktop` on NixOS desktops, `programs/apps.nix` on every graphical host |
| `home/hosts/<host>.nix`        | One machine's home extras (atlas: Kraken screen, workspace layout)                                                   |
| `overlays/default.nix`         | Every patched or rebuilt nixpkgs package, each with why and when it can go                                           |
| `overlays/expiry.nix`          | The same "when it can go", as data CI can check                                                                      |
| `pkgs/`                        | Packages nixpkgs doesn't have                                                                                        |

Nixpkgs fixes go in `overlays/default.nix`, never inline in a module. Host-specific settings go in
the host's files, never behind a `meta.hostname` check in a shared module.

Each overlay carries a comment saying why it exists and when to drop it, and a matching entry in
`overlays/expiry.nix`: either `nixpkgsAbove "<package>" "<version>"` (expired once every nixpkgs it
is applied to, `nixpkgs`, `unstable` and hermes's nixos-raspberrypi pin, has a newer version) or
`manual "<what to look for>"` (not checkable, never reported). `nix flake check` fails if an overlay
has no entry or an entry has no overlay, so a patch can't land without a removal condition. When a
flake update makes a condition true, its PR gets a comment (`.github/scripts/overlay-expiry.sh`)
naming the overlay to remove.

</details>

## Updates

Every flake input that moved is updated in one pull request a night, so the hosts build once.
`flake-update.yml` runs nightly (or on demand): it finds the inputs with a newer commit, updates
them one at a time (an input that fails to fetch is left out and named), and opens or refreshes
`flake-update/all` as `bot-cecil`. An input that breaks the build is held back by naming it in the
repository variable `FLAKE_UPDATE_SKIP`. The pull request is written the way Renovate writes a
grouped one (an update table with a row per input, a rebase box, the `stop-updating` label)
because [Clarence](https://github.com/coredev-uk/clarence) rules on it as on Renovate's, and
nothing else merges it:

- Clarence merges the update once its checks pass, with no minimum age for the locked commits
  (between 08:00 and 22:00 London time), and waits for
  `evaluate`, `atlas`, `poseidon`, `hermes` and `iris` to pass on `main`. A merge that breaks
  `main` is reverted. The policy is `policy-nixos.json` in
  [home-ops](https://github.com/coredev-uk/home-ops/blob/main/docs/renovate-and-clarence.md).
- `hosts.yml` builds each update (poseidon only when its system changes), pushes it to the binary
  cache, and comments how every host's closure changes: the packages that changed version and the
  closure's size, against main's build. `poseidon` also passes, unbuilt, when GitHub has no macOS
  runner to give it (the run's `poseidon` job says so); the weekly run tries again.
- The same pull request says which overlays the update lets go (above).

A hand-made pull request (`nix flake update <input>` on a branch) gets Clarence's card but is never
merged on its own; merge it with `@bot-clarence merge` once its checks pass.

## Bootstrap

Clone the repo, run `nix develop` then `./install-with-disk`.

<details>
<summary>Installing NixOS with Disko</summary>

Boot the NixOS installer, clone this repository, enter the dev shell, then run:

```sh
nix develop
./install-with-disk atlas
```

Destructive. For `atlas`, Disko wipes the WD_BLACK SN770 (by `/dev/disk/by-id/`, see
`hosts/atlas/disks.nix`) and creates GPT, an unencrypted `/boot` ESP, a LUKS container
`cryptroot` and btrfs subvolumes. Install Windows on the other NVMe first for dual boot. Expect
the LUKS passphrase prompt during install and at boot.

The installer runs Disko, installs the flake configuration, then copies this repository to
`/mnt/home/<user>/.dotfiles`.

Secure Boot uses Lanzaboote. The installer creates sbctl keys at `/mnt/var/lib/sbctl` before
`nixos-install`; firmware enrollment is manual. After the first boot, run:

```sh
sudo sbctl status
sudo sbctl enroll-keys --microsoft
sudo nixos-rebuild switch --flake ~/.dotfiles#atlas
sudo sbctl verify
```

Then reboot into firmware setup and enable Secure Boot. `--microsoft` keeps Microsoft keys (Windows
11 dual boot, firmware option ROMs). On ASUS boards set Secure Boot `OS Type` to `Windows UEFI Mode`;
without a setup-mode option, erase the Platform Key instead of clearing all keys. Old keys under
`/etc/secureboot` must be migrated first:

```sh
sudo sbctl setup --migrate
```

</details>

<details>
<summary>Setting up poseidon (macOS)</summary>

poseidon is a MacBook Pro on nix-darwin, with Determinate Nix managing Nix itself and
nix-homebrew the casks and App Store apps (`hosts/poseidon/extra.nix`).

1. Install [Determinate Nix](https://docs.determinate.systems/) (its `.pkg`, or the curl line in
   `extra.nix`) and sign in to the App Store.
2. Clone this repository to `~/.dotfiles` and switch once with the pinned nix-darwin; from then
   on `nh darwin switch`:

   ```sh
   nix build .#darwinConfigurations.poseidon.system
   sudo ./result/sw/bin/darwin-rebuild switch --flake .#poseidon
   ```

   Give the terminal App Management (System Settings → Privacy & Security) first: Home Manager
   copies its apps into `~/Applications/Home Manager Apps` and stops without it.

3. Proton Pass: sign in, enable its SSH agent (Settings → SSH agent) and Start at login.
4. The Forgejo YubiKeys: `ssh-keygen -K` with each key in, renamed to
   `~/.ssh/id_ed25519_sk_forgejo` and `~/.ssh/id_ed25519_sk_forgejo_backup`.
5. Approve Tailscale's system extension; it logs in to Headscale (`hs.hera.ac`) by policy. Give
   Vicinae Accessibility.
6. Microsoft Defender scans `/nix` in real time, which slows store unpacking. Exclude it once
   (`mdatp` is too slow to run on every switch):

   ```sh
   sudo mdatp exclusion folder add --path /nix/
   ```

</details>

<details>
<summary>Agents on atlas (Paseo)</summary>

Paseo's daemon runs on atlas from boot (`home/common/programs/paseo.nix`). From another machine, add
it in the app: Settings → Add host → Remote SSH, `ssh://atlas`. In sona-rs its agents commit, push and
open pull requests as `bot-cliffe`, with no YubiKey and nobody signed in. In other repositories they
commit as you, so before leaving atlas for a while, run `headless` on a text console: it keeps the
signing key available (`hosts/common/desktop/headless.nix`).

Give the bot its token once, and again when it changes:

```sh
umask 077; mkdir -p ~/.local/state/paseo/tea
cat >~/.local/state/paseo/tea/config.yml <<EOF
logins:
  - name: git.coredev.uk
    url: https://git.coredev.uk
    token: "$(pass-cli item view pass://Kubernetes/forgejo/BOT_CLIFFE_TOKEN)"
    user: bot-cliffe
    default: true
    version_check: false
EOF
```

</details>

<details>
<summary>Developing for Windows on atlas (windows-dev)</summary>

`windows-dev` is a disposable Windows 11 VM beside the desktop, for building and testing Windows
programs from Linux, mostly by coding agents. It uses no GPU, so atlas's stays with the desktop.
`hosts/common/services/windows-dev` describes all of it; `windows-dev` alone lists its commands.

```sh
windows-dev build                                 # once, about 20 minutes, unattended
windows-dev copy app.exe windows-dev:C:/work/
windows-dev launch 'app.exe --flag'               # on the desktop, as an ordinary user
windows-dev shot screen.png
windows-dev ssh 'type C:\work\run\stderr.txt'
windows-dev reset                                 # back to the clean disk, in seconds
```

The Windows it installs is Microsoft's evaluation: free, for testing, 90 days from each `build`.
Build again when it ends, and for Windows' updates.

What it can't show: hardware video decoding (4K plays as a slideshow), HDCP, and anything that
depends on a real graphics driver. Protected video starts about 10 seconds late, then runs smoothly.
Check those on athena. Screenshots can contain protected video: don't keep or share those.

</details>

<details>
<summary>Setting up athena (Windows and NixOS-WSL)</summary>

athena is atlas's Windows install on the other drive, for gaming; Windows development is
`windows-dev` on atlas (above). Linux is `nixosConfigurations.athena` and `paul@athena` (NixOS-WSL). Windows config is in
`hosts/athena/windows`:

| File                          | What it describes                                                                                                                                           |
| :---------------------------- | :---------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `gaming.winget` | Apps and registry settings (a WinGet configuration)                                                                                      |
| `winutil.json`                | The WinUtil debloat, run once with `-Debloat`                                                                                                               |
| `default.nix`                 | The home files, rendered from the Linux modules (ssh and the shell from `paul@athena`; Wintty, Vicinae, fonts) and laid out by Windows folder |
| `shell.nix`, `zen.nix`        | PowerShell's profile from zsh's settings; atlas's Zen for Windows                                                                                           |
| `apply.ps1`                   | Builds the above in WSL and puts it all in place                                                                                                            |

On a fresh stock Windows 11: sign in, install Proton Pass and enable its SSH agent (Settings → SSH
agent), and install the Wintty sponsor build from wintty.io. Then, from any Nix (another WSL
distro, or atlas), build the distribution and install it from an elevated PowerShell:

```sh
nix build .#nixosConfigurations.athena.config.system.build.tarballBuilder
sudo ./result/bin/nixos-wsl-tarball-builder   # writes nixos.wsl
```

```powershell
wsl --install --from-file nixos.wsl --name NixOS
wsl --set-default NixOS
```

In NixOS, clone this repository to `~/.dotfiles` and run `nh home switch`. Then apply Windows'
half, elevated, the first time with `-Debloat` (WinUtil's tweaks and app removals). `-Test`
shows what has drifted:

```powershell
powershell -ExecutionPolicy Bypass -File \\wsl.localhost\NixOS\home\paul\.dotfiles\hosts\athena\windows\apply.ps1 -Debloat
```

What winget can't install is listed at the top of `gaming.winget`. Zen gets atlas's setup
(`zen.nix`) once it has a profile: start it once, close it, apply again.

</details>

<details>
<summary>Setting up hermes (Raspberry Pi 4)</summary>

hermes is a Raspberry Pi 4 with a PoE+ HAT on the IoT VLAN: Home Assistant's Bluetooth proxy
([btproxy](https://github.com/yuzi-co/btproxy), the ESPHome API on port 6053, open to Home
Assistant's address only), its Zigbee radio (a Sonoff Dongle Plus MG24 under Zigbee2MQTT, for the
flat's Hive heating, with Mosquitto for Home Assistant's MQTT integration and the frontend on port
8099 for the LAN; `zigbee.nix`), and a watchdog from outside the cluster: Gatus (`hosts/hermes/watchdog.nix`)
sends Pushover alerts when Home Assistant, `status.hera.ac` or Alertmanager's Watchdog heartbeat
goes quiet, and node_exporter with SD card metrics (`metrics.nix`) is scraped by the cluster. Its
kernel, firmware and boot loader come from [nixos-raspberrypi](https://github.com/nvmd/nixos-raspberrypi),
whose cache has the kernel built.

1. Run the `Hosts` workflow by hand on main (on GitHub's mirror) and download the `hermes-sd-image` artifact from
   hermes' job.
2. Write it to the SD card:

   ```sh
   unzip hermes-sd-image.zip
   zstdcat nixos-image-rpi4-kernel.img.zst | sudo dd of=/dev/sdX bs=4M conv=fsync status=progress
   ```

3. Boot it on a switch port whose native network is the IoT VLAN, reserve its address in UniFi,
   and SSH in as paul (atlas's key). From then on it follows main each morning, like atlas.
4. In Home Assistant, add an ESPHome device at hermes' address, port 6053, with the key from
   `ssh hermes sudo cat /var/lib/btproxy/api.key`, and set the proxy's Bluetooth scanning mode to
   Active.
5. Give Gatus its secrets from 1Password, with home-ops' `.env` loaded for `op`:

   ```sh
   printf '%s\n' \
     'PUSHOVER_TOKEN={{ op://kubernetes/alertmanager/ALERTMANAGER_PUSHOVER_TOKEN }}' \
     'PUSHOVER_USER_KEY={{ op://kubernetes/pushover/PUSHOVER_USER_KEY }}' \
     'HEARTBEAT_TOKEN={{ op://kubernetes/alertmanager/HERMES_HEARTBEAT_TOKEN }}' \
     | op inject | ssh hermes 'sudo install -D -m 0600 /dev/stdin /var/lib/secrets/gatus.env'
   ```

6. Bring the Zigbee network back, so the Hive stays paired: the network key, coordinator backup,
   device list and MQTT passwords are in Proton Pass (`hermes Zigbee2MQTT backup` in the Kubernetes
   vault). Boot the new card with the MG24 dongle unplugged, so Zigbee2MQTT can't form a network
   with a fresh key on it, then restore (`zigbee-secrets` keeps files that exist), plug the dongle
   in and start:

   ```sh
   ssh hermes 'sudo systemctl stop zigbee2mqtt mosquitto'
   pass-cli item view --vault-name Kubernetes --item-title 'hermes Zigbee2MQTT backup' --field archive \
     | base64 -d | ssh hermes 'sudo tar -xzpf - -C /var/lib'
   ssh hermes 'sudo systemctl start mosquitto zigbee2mqtt'
   ```

   After pairing a device, refresh the backup:

   ```sh
   pass-cli item update --vault-name Kubernetes --item-title 'hermes Zigbee2MQTT backup' --field \
     "archive=$(ssh hermes 'sudo tar -czf - -C /var/lib zigbee2mqtt zigbee-secrets' | base64 -w0)"
   ```

</details>

## Credits

Built on others' configurations, notably [jnsgruk/nixos-config](https://github.com/jnsgruk/nixos-config).

## Licence

Licensed under the MIT License ([LICENSE](LICENSE)).
