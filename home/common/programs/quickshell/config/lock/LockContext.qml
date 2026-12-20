import QtQuick
import Quickshell
import Quickshell.Services.Pam
import Quickshell.Wayland

// Password check via PAM against the quickshell-lock service. Idle locks (`quickshell-lock --grace`)
// also open a grace period in which any input unlocks.
AuthContext {
    id: root

    // Wall-clock deadline: it keeps running through suspend, so a sleep inside the window can't carry it to the wake.
    readonly property real graceSeconds: parseFloat(Quickshell.env("QS_LOCK_GRACE")) || 0
    // Set when the lock turned the screens off (the 30 s IdleMonitor below).
    property bool screensOff: false

    checking: pam.active
    graceUntil: Date.now() + graceSeconds * 1000
    graceOpen: graceSeconds > 0

    onSubmitted: pam.start()

    PamContext {
        id: pam

        // /etc/pam.d/quickshell-lock comes from security.pam.services in hosts/common/desktop/hyprland.nix.
        config: "quickshell-lock"

        onPamMessage: {
            if (responseRequired)
                respond(root.currentText);
            else
                root.notice(message, messageIsError);
        }

        onCompleted: result => {
            if (result === PamResult.Success)
                root.succeed();
            else
                root.fail(result === PamResult.MaxTries ? "Too many attempts" : "Incorrect password");
        }

        onError: error => root.fail(`Authentication unavailable (${PamError.toString(error)})`)
    }

    // Wall clock too: a Timer doesn't count a suspend and would leave the indicator up after a wake.
    Timer {
        interval: 250
        repeat: true
        running: root.graceOpen
        onTriggered: {
            if (Date.now() >= root.graceUntil)
                root.graceOpen = false;
        }
    }

    // Idle after 0.1 s without input, from the compositor so it hears every screen. Inhibitors
    // ignored: playing music holds one.
    IdleMonitor {
        enabled: root.graceOpen
        timeout: 0.1
        respectInhibitors: false

        // Turning it off also reads as "not idle": check the window is still open.
        onIsIdleChanged: {
            if (!isIdle && root.graceOpen && Date.now() < root.graceUntil && !root.unlocking)
                root.succeed();
        }
    }

    // Screens off after 30 s without input on the lock, however it was locked (hypridle only blanks
    // 5.5 min after the last input), so the clock doesn't sit on the panel. Hyprland's
    // key_press_enables_dpms / mouse_move_enables_dpms wake them; the enable here is a backstop.
    IdleMonitor {
        enabled: !root.unlocking
        timeout: 30
        respectInhibitors: false

        onIsIdleChanged: {
            if (isIdle) {
                root.screensOff = true;
                Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.dpms({ action = "disable" })']);
            } else if (root.screensOff) {
                root.screensOff = false;
                Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.dpms({ action = "enable" })']);
            }
        }
    }
}
