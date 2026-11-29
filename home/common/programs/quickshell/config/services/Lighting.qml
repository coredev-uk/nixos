pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Case and peripherals' RGB via the system's OpenRGB server (openrgb.service, hosts/common/desktop/rgb.nix)
// through the quickshell-rgb helper (scripts/rgb.py): plain colours, per-LED effects, off, on every
// device at once. A choice is recorded for the engine (quickshell-rgb.service), which draws it and
// reapplies it when the server restarts; every helper run prints the state after it, so a click and a
// read are one process. The desk strip (Home Assistant) follows the look as one colour, or takes on,
// off or one of its scenes on its own; the engine sends it, so while that's pending the state is
// read again every 1.5 s, for 30 s at most.
Singleton {
    id: root

    property bool known: false
    // The server answered, and the engine is running.
    property bool running: false
    property bool engine: false
    // [{ name, leds }]
    property var devices: []
    // [{ id, name, kind: "color" | "effect" | "off", colors: ["#rrggbb"] }]
    property var looks: []
    readonly property var colours: looks.filter(look => look.kind !== "effect")
    readonly property var effects: looks.filter(look => look.kind === "effect")
    // The chosen look's id ("" for none).
    property string current: ""
    property string error: ""
    // { name, available, on, effect, effects: [str], choice: "" | "on" | "off" | "scene:NAME",
    //   pending, error }, or null before the engine first read it.
    property var strip: null
    property int stripPolls: 0
    property string pending: ""

    function refresh() {
        run("", ["quickshell-rgb", "status"]);
    }

    function choose(id: string) {
        stripPolls = 0;
        run(id, ["quickshell-rgb", "set", id]);
    }

    // "follow", "on", "off", or a scene's name.
    function chooseStrip(choice: string) {
        stripPolls = 0;
        const args = ["follow", "on", "off"].includes(choice) ? [choice] : ["scene", choice];
        run(`strip:${choice}`, ["quickshell-rgb", "strip", ...args]);
    }

    // One helper at a time; a choice asked for while one runs replaces any other waiting, and a
    // read waits behind it rather than overtaking it.
    function run(choice: string, command: var) {
        if (helper.running) {
            if (choice !== "" || helper.queued === null)
                helper.queued = {
                    choice,
                    command
                };
            return;
        }
        pending = choice;
        helper.command = command;
        helper.running = true;
    }

    function finished(text: string) {
        let reading;
        try {
            reading = JSON.parse(text);
        } catch (e) {
            error = "The OpenRGB helper gave no answer.";
            pending = "";
            known = true;
            return;
        }
        known = true;
        running = reading.running;
        engine = reading.engine;
        devices = reading.devices;
        looks = reading.looks;
        current = reading.look;
        error = reading.error;
        strip = reading.strip;
        pending = "";
    }

    Component.onCompleted: refresh()

    Timer {
        interval: 1500
        repeat: true
        running: root.strip !== null && root.strip.pending && root.stripPolls < 20
        onTriggered: {
            root.stripPolls += 1;
            root.refresh();
        }
    }

    Process {
        id: helper

        property var queued: null

        stdout: StdioCollector {
            id: helperOut
            onStreamFinished: root.finished(helperOut.text)
        }
        onExited: {
            const next = queued;
            queued = null;
            if (next !== null)
                Qt.callLater(() => root.run(next.choice, next.command));
        }
    }
}
