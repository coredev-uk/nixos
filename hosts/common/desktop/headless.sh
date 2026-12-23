# shellcheck shell=bash
# The body of `headless` (./headless.nix).

agent=headless-ssh-agent
keyring=headless-keyring
socket="$HOME/.ssh/proton-pass-ssh-agent.sock"

die() {
	echo "headless: $*" >&2
	exit 1
}

# One at a time: systemctl stops none of several units when one of them is missing.
stop_signing() {
	systemctl --user stop "$agent" 2>/dev/null || true
	systemctl --user stop "$keyring" 2>/dev/null || true
}

if [ "${1:-}" = off ]; then
	# The greeter's login starts its own keyring, and Proton Pass's app takes the socket again.
	stop_signing
	sudo systemctl start graphical.target
	exit
fi
[ $# -eq 0 ] || die "usage: headless [off]"

# Over ssh too: after a reboot nobody may be at the machine.
terminal="$(tty)" || die "needs a terminal, to ask for the password"
[[ $terminal == /dev/tty[0-9]* || -n ${SSH_CONNECTION:-} ]] ||
	die "this closes the desktop, and any terminal in it: run it on a text console (Ctrl+Alt+F3) or over ssh"

# Before the session ends, or greetd shows the greeter again. The target too: a system upgrade
# starts whatever an active target wants.
sudo systemctl stop graphical.target greetd
if systemctl --user --quiet is-active graphical-session.target; then
	uwsm stop || true
	for _ in $(seq 30); do
		systemctl --user --quiet is-active graphical-session.target || break
		sleep 1
	done
	systemctl --user --quiet is-active graphical-session.target && die "the desktop didn't close"
fi
# Apps the session started that outlive it. Services, Paseo's among them, aren't scopes.
systemctl --user stop 'app-*.scope' || true
# Paseo's service gives way to a daemon its app started, which has closed with the app.
systemctl --user start paseo || true

# Commits are signed with a key in Proton Pass, whose app has just closed: its CLI serves the keys
# at the same socket. The CLI's own login is in the keyring, whose daemon ends with the login
# session that started it, this one too. So both run as services.
if ! systemctl --user --quiet is-active "$keyring"; then
	IFS= read -rsp "Password, to unlock the keyring: " password
	echo
	secret="$(mktemp -p "$XDG_RUNTIME_DIR")"
	trap 'rm -f "$secret"' EXIT
	printf %s "$password" >"$secret"
	unset password
	systemd-run --user --quiet --collect --unit="$keyring" --property="StandardInput=file:$secret" \
		"$(command -v gnome-keyring-daemon)" --replace --foreground --unlock --components=secrets
	sleep 2
	rm -f "$secret"
fi
systemctl --user stop "$agent" 2>/dev/null || true
rm -f "$socket"
systemd-run --user --quiet --collect --unit="$agent" --property=Restart=on-failure --property=RestartSec=10 \
	--setenv=PROTON_PASS_LINUX_KEYRING=dbus \
	"$(command -v pass-cli)" ssh-agent start --socket-path "$socket"
keys="NONE"
for _ in $(seq 30); do
	if SSH_AUTH_SOCK="$socket" timeout 5 ssh-add -l >/dev/null 2>&1; then
		keys="ready"
		break
	fi
	sleep 1
done
if [ "$keys" = NONE ]; then
	# Asks for the password again next time.
	stop_signing
	echo "headless: no signing keys, so commits will fail. Run headless again if the password was wrong," >&2
	echo "otherwise see: journalctl --user -u $agent" >&2
fi

# The console the screens now show stays lit otherwise. Written to the one in front, which over ssh
# isn't this terminal: off after a minute, and again a minute after a key or a kernel message.
setterm --term linux --blank 1 | sudo tee /dev/tty0 >/dev/null
# The lights, after the keyring: the desk strip's token is in it. Then the cooler's screen, which
# only root reaches without a session at the machine.
systemctl --user start quickshell-rgb-off || true
sudo "$(command -v liquidctl)" --match kraken set lcd screen brightness 0 || true

echo "The desktop is closed, the lights are off. The screens turn off in a minute."
echo "Paseo: $(systemctl --user is-active paseo || true)   signing keys: $keys   ssh: $(systemctl is-active sshd || true)"
free -h | sed -n 1,2p
echo "Now log out: exit"
