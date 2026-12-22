# shellcheck shell=bash disable=SC2016,SC2154
# The body of `windows-dev` (./default.nix, which sets the variables it starts from).

state="${XDG_DATA_HOME:-$HOME/.local/share}/windows-dev"
clean="$name-clean.qcow2"

virsh() { command virsh -q -c qemu:///system "$@"; }
say() { echo "windows-dev: $*" >&2; }
die() {
	say "$*"
	exit 1
}

usage() {
	cat <<-EOF
		windows-dev: a disposable Windows 11 VM.

		  build              install Windows from scratch and seal the clean disk
		  up                 start it and wait for ssh
		  down               shut it down
		  reset              throw away every change since \`build\`, and start it
		  status             whether it runs

		  ssh [command]      a cmd.exe shell, or one command, as administrator
		  ps                 run the PowerShell on stdin, as administrator
		  copy <file>… <to>  copy files in, or out from windows-dev:C:/…
		  launch <command>   start a program on the signed-in desktop, as an ordinary user;
		                     put it under C:\\work. Its output and exit code land in C:\\work\\run
		  forward <port>…    make ports of this machine's loopback reachable on the VM's, until ^C

		  shot <file.png>    a screenshot
		  key <KEY_…>…       press keys together (virsh send-key names)
		  click <x> <y>      left click at a screenshot's pixel
		  view               open its screen in a window
	EOF
}

ssh_config() {
	mkdir -p "$state"
	cat >"$state/ssh_config" <<-EOF
		Host $name
		  HostName $ip
		  User dev
		  IdentityFile $state/key
		  IdentitiesOnly yes
		  IdentityAgent none
		  UserKnownHostsFile $state/known_hosts
		  StrictHostKeyChecking accept-new
		  BatchMode yes
		  ConnectTimeout 5
		  LogLevel ERROR
	EOF
}

remote() { ssh -F "$state/ssh_config" "$name" "$@"; }

# PowerShell on stdin. As -EncodedCommand, so nothing on the way re-quotes it.
powershell() {
	local code
	code="$({
		echo '$ProgressPreference = "SilentlyContinue"'
		cat
	} | iconv -t UTF-16LE | base64 -w0)"
	remote "powershell -NoProfile -ExecutionPolicy Bypass -OutputFormat Text -EncodedCommand $code"
}

running() { [ "$(virsh domstate "$name" 2>/dev/null)" = running ]; }
has_volume() { virsh vol-info "$1" --pool default >/dev/null 2>&1; }

# Waits up to $1 seconds until setup is done and the user is signed in: ssh answers before there
# is a desktop, and Windows drops a program launched then without a word.
wait_ready() {
	local deadline=$((SECONDS + $1))
	until remote 'type C:\work\setup.done && tasklist /nh /fi "imagename eq explorer.exe"' 2>/dev/null |
		grep -q "explorer.exe"; do
		running || die "the VM stopped"
		((SECONDS < deadline)) || die "no answer over ssh; see its screen with: windows-dev view"
		sleep 3
	done
}

wait_off() {
	local deadline=$((SECONDS + 180))
	while running; do
		((SECONDS < deadline)) || die "it doesn't shut down"
		sleep 2
	done
}

define() {
	local xml
	xml="$(mktemp)"
	sed "s|@STATE@|$state|g" "$1" >"$xml"
	virsh define "$xml" >/dev/null
	rm -f "$xml"
	# Live only while the network runs, which `default` does from boot.
	if ! virsh net-dumpxml default | grep -q "ip='$ip'"; then
		virsh net-update default add-last ip-dhcp-host "$reservation" --live --config >/dev/null
	fi
}

fresh_disk() {
	if has_volume "$name.qcow2"; then virsh vol-delete "$name.qcow2" --pool default >/dev/null; fi
	virsh vol-create-as default "$name.qcow2" "$disk_size" --format qcow2 \
		--backing-vol "$clean" --backing-vol-format qcow2 >/dev/null
}

start() {
	running && return
	define "$run_xml"
	virsh start "$name" "$@" >/dev/null
}

build() {
	mkdir -p "$state"
	chmod 700 "$state"
	if ! echo "$iso_sha256  $state/windows.iso" | sha256sum --check --status 2>/dev/null; then
		say "downloading Windows (7 GB)"
		curl --progress-bar --fail --location --continue-at - --output "$state/windows.iso.part" "$iso_url"
		echo "$iso_sha256  $state/windows.iso.part" | sha256sum --check --status ||
			die "the image doesn't match its hash; delete $state/windows.iso.part to start over"
		mv "$state/windows.iso.part" "$state/windows.iso"
	fi
	[ -f "$state/key" ] || ssh-keygen -q -t ed25519 -N "" -C "$name" -f "$state/key"
	[ -f "$state/password" ] || (umask 077 && head -c 15 /dev/urandom | base64 | tr '+/' 'xy' >"$state/password")

	local disc
	disc="$(mktemp -d)"
	cp -r "$seed/." "$disc"
	chmod -R u+w "$disc"
	sed -i "s|@PASSWORD@|$(cat "$state/password")|g" "$disc/autounattend.xml"
	cp "$state/key.pub" "$disc/"
	rm -f "$state/seed.iso"
	(umask 077 && xorriso -as mkisofs -quiet -V WINDOWSDEV -J -r -o "$state/seed.iso" "$disc" 2>/dev/null)
	rm -rf "$disc"

	if running; then virsh destroy "$name" >/dev/null; fi
	for volume in "$name.qcow2" "$clean"; do
		if has_volume "$volume"; then virsh vol-delete "$volume" --pool default >/dev/null; fi
	done
	virsh vol-create-as default "$clean" "$disk_size" --format qcow2 >/dev/null
	rm -f "$state/known_hosts"

	define "$install_xml"
	virsh start "$name" --reset-nvram >/dev/null
	# "Press any key to boot from CD or DVD": arrow keys do nothing if they come late.
	for _ in $(seq 15); do
		virsh send-key "$name" KEY_DOWN >/dev/null 2>&1 || true
		sleep 1
	done
	say "installing Windows; no need to touch it"
	# The network cable goes in at the desktop, once setup.ps1 has the guest agent running: online,
	# Windows looks for updates before the first sign-in, and when that fails it stops and asks.
	local deadline=$((SECONDS + 3600))
	until virsh qemu-agent-command "$name" '{"execute":"guest-ping"}' >/dev/null 2>&1; do
		((SECONDS < deadline)) || die "setup doesn't get to the desktop; see its screen with: windows-dev view"
		sleep 3
	done
	virsh domif-setlink "$name" "$mac" up >/dev/null
	wait_ready 1800

	say "sealing the clean disk"
	remote 'shutdown /s /t 0' || true
	wait_off
	rm -f "$state/seed.iso"
	fresh_disk
	start
	wait_ready 300
	say "ready"
}

reset() {
	has_volume "$clean" || die "nothing to go back to: run windows-dev build"
	if running; then virsh destroy "$name" >/dev/null; fi
	fresh_disk
	start --reset-nvram
	wait_ready 300
}

launch() {
	local command
	command="$(printf %s "$*" | base64 -w0)"
	remote "powershell -NoProfile -ExecutionPolicy Bypass -File C:\\work\\launch.ps1 $command"
}

# The tablet's axes run from 0 to 32767 whatever the resolution.
click() {
	local size width height x y shot
	shot="$(mktemp --suffix=.png)"
	virsh screenshot "$name" "$shot" >/dev/null
	size="$(od -An -tu1 -j16 -N8 "$shot")"
	rm -f "$shot"
	read -r -a size <<<"$size"
	width=$((size[2] * 256 + size[3]))
	height=$((size[6] * 256 + size[7]))
	x=$(($1 * 32767 / width))
	y=$(($2 * 32767 / height))
	local move="{\"type\":\"abs\",\"data\":{\"axis\":\"x\",\"value\":$x}},{\"type\":\"abs\",\"data\":{\"axis\":\"y\",\"value\":$y}}"
	local down
	for down in "" true false; do
		local events="$move"
		if [ -n "$down" ]; then events="{\"type\":\"btn\",\"data\":{\"button\":\"left\",\"down\":$down}}"; fi
		virsh qemu-monitor-command "$name" \
			"{\"execute\":\"input-send-event\",\"arguments\":{\"events\":[$events]}}" >/dev/null
		sleep 0.05
	done
}

command="${1:-}"
[ $# -eq 0 ] || shift
ssh_config
case "$command" in
build) build ;;
up)
	has_volume "$name.qcow2" || die "not installed: run windows-dev build"
	start
	wait_ready 300
	;;
down)
	running || exit 0
	virsh shutdown "$name" >/dev/null
	wait_off
	;;
reset) reset ;;
status)
	virsh domstate "$name" 2>/dev/null || die "not installed: run windows-dev build"
	;;
ssh) remote "$@" ;;
ps) powershell ;;
copy) scp -q -r -F "$state/ssh_config" "$@" ;;
launch) launch "$@" ;;
forward)
	ports=()
	for port in "$@"; do ports+=(-R "127.0.0.1:$port:127.0.0.1:$port"); done
	exec ssh -F "$state/ssh_config" -N -o ExitOnForwardFailure=yes "${ports[@]}" "$name"
	;;
shot) virsh screenshot "$name" "$1" >/dev/null ;;
key) virsh send-key "$name" "$@" >/dev/null ;;
click) click "$@" ;;
view) exec virt-viewer -c qemu:///system "$name" ;;
*) usage ;;
esac
