import QtQuick
import Quickshell
import qs.common
import "../common/sun.js" as Sun

// Bottom-left: time over the date, the day arc and the next sunrise/sunset (the wallpaper follows
// the sun). The arc is the bar clock's at this size. The date line gives way to the password
// (LockPrompt) while it's up.
Item {
    id: root

    required property AuthContext context
    property real s: 1
    property real margin: 80
    property real lineHeight: 56

    readonly property real clockSize: Math.round(300 * s)
    readonly property bool engaged: context.active && !context.unlocking
    // At rest the time and date line step around a 3 × 3 grid as each minute turns, so the big
    // bright figures never hold the same pixels long enough to leave a ghost (IPS image retention).
    // Engaged, they return to the margin so the time sits over the password field.
    readonly property real shift: Math.round(12 * s)
    readonly property point drift: {
        const steps = [[0, 0], [1, -1], [-1, 1], [1, 1], [-1, -1], [0, 1], [1, 0], [0, -1], [-1, 0]];
        const [dx, dy] = steps[Math.floor(clock.date.getTime() / 60000) % steps.length];
        return Qt.point(dx * shift, dy * shift);
    }

    // wlsunset's location, set by the lock and greeter wrappers.
    readonly property real latitude: parseFloat(Quickshell.env("QS_LATITUDE") ?? "")
    readonly property real longitude: parseFloat(Quickshell.env("QS_LONGITUDE") ?? "")
    readonly property bool located: !isNaN(latitude) && !isNaN(longitude)
    readonly property var sun: located ? Sun.next(clock.date, latitude, longitude) : null
    readonly property var day: located ? Sun.events(clock.date, latitude, longitude) : null

    function dayFraction(date: date): real {
        return (date.getHours() * 60 + date.getMinutes()) / 1440;
    }

    transform: Translate {
        x: root.engaged ? 0 : root.drift.x
        y: root.engaged ? 0 : root.drift.y

        Behavior on x {
            NumberAnimation {
                duration: Theme.durationMove
                easing.type: Theme.easing
            }
        }

        Behavior on y {
            NumberAnimation {
                duration: Theme.durationMove
                easing.type: Theme.easing
            }
        }
    }

    SystemClock {
        id: clock

        precision: SystemClock.Minutes
    }

    // The first digit's ink is measured so the time aligns with the date line whatever the leading digit's side bearing.
    TextMetrics {
        id: ink

        font: time.font
        text: time.text
    }

    Text {
        id: time

        x: root.margin - Math.round(ink.tightBoundingRect.x)
        y: parent.height - root.margin - root.lineHeight - Math.round(40 * root.s) - baselineOffset
        text: Qt.formatTime(clock.date, "HH:mm")
        color: Theme.text
        font.family: Theme.displayFontFamily
        font.pixelSize: root.clockSize
        font.weight: Font.Light
        font.letterSpacing: -0.03 * root.clockSize
        font.features: Theme.fontFeatures
        // Distance-field glyphs facet at this size; outlines stay smooth.
        renderType: Text.CurveRendering
    }

    Row {
        x: root.margin
        y: parent.height - root.margin - (root.lineHeight + height) / 2
        spacing: Math.round(40 * root.s)
        opacity: root.engaged ? 0 : 1
        visible: opacity > 0

        transform: Translate {
            y: root.engaged ? Math.round(16 * root.s) : 0

            Behavior on y {
                NumberAnimation {
                    duration: 300
                    easing.type: Theme.easing
                }
            }
        }

        Behavior on opacity {
            NumberAnimation {
                duration: 220
                easing.type: Theme.easing
            }
        }

        Text {
            text: Qt.formatDate(clock.date, "dddd d MMMM")
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(26 * root.s)
            font.weight: Font.Medium
            renderType: Text.CurveRendering
        }

        Item {
            id: arc

            readonly property real rise: root.day ? root.dayFraction(root.day.rise) : 0
            readonly property real set: root.day ? root.dayFraction(root.day.set) : 0
            readonly property real now: root.dayFraction(clock.date)
            readonly property real track: Math.round(3 * root.s)

            anchors.verticalCenter: parent.verticalCenter
            visible: root.day !== null
            width: Math.round(360 * root.s)
            height: Math.round(12 * root.s)

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: arc.track
                color: Theme.rule
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: Math.round(arc.rise * arc.width)
                width: Math.round((arc.set - arc.rise) * arc.width)
                height: arc.track
                color: Theme.tint(Theme.text, 0.42)
            }

            // Tick across the track with its time under it (outside the arc's height so the line stays centred on the date).
            Repeater {
                model: root.day ? [root.day.rise, root.day.set] : []

                Item {
                    id: tick

                    required property var modelData
                    readonly property real at: Math.round(root.dayFraction(modelData) * arc.width)

                    anchors.fill: parent

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        x: tick.at - Math.floor(width / 2)
                        width: Math.max(1, Math.round(1.5 * root.s))
                        height: Math.round(10 * root.s)
                        color: Theme.tint(Theme.text, 0.7)
                    }

                    Text {
                        x: tick.at - Math.round(implicitWidth / 2)
                        y: parent.height / 2 + Math.round(12 * root.s)
                        text: Qt.formatTime(tick.modelData, "HH:mm")
                        color: Theme.text2
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(14 * root.s)
                        font.features: Theme.fontFeatures
                    }
                }
            }

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: Math.round(arc.now * arc.width) - width / 2
                width: Math.round(11 * root.s)
                height: width
                radius: width / 2
                color: Theme.gilt
                border.color: Theme.ground
                border.width: Math.max(1, Math.round(2 * root.s))
            }
        }

        Text {
            visible: root.sun !== null
            text: root.sun ? `${root.sun.label} ${Qt.formatTime(root.sun.time, "HH:mm")}` : ""
            color: Theme.text2
            font.family: Theme.fontFamily
            font.pixelSize: Math.round(26 * root.s)
            font.weight: Font.Medium
            font.features: Theme.fontFeatures
            renderType: Text.CurveRendering
        }
    }
}
