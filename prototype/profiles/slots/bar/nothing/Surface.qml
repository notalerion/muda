// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/bar/Bar.qml
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing"
import "../../../styles/nothing/glyph"
import "../menu.js" as Menu

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: true
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: root.committed && root.shown ? root.reservedSize : 0

    readonly property string screenNameKey: root.screen ? root.screen.name : ""
    readonly property var options: root.services.taskbar
    readonly property bool vert: Theme.barAt !== "top"
    readonly property string side: root.vert ? "left" : "top"
    readonly property bool docked: root.options.get("shape") === "full"
    readonly property int thickness: ({ small: 52, large: 76 })[root.options.get("height")] ?? Number(root.tokens?.thickness ?? 64)
    readonly property int margin: root.docked ? 0 : root.options.get("margin")
    readonly property int corner: root.docked ? 0 : Math.min(root.thickness / 2, root.options.get("radius"))
    readonly property int reservedSize: root.shown ? Math.ceil((root.thickness + root.margin) * stage.s) : 1
    readonly property bool shown: !root.options.get("hiddenScreens").includes(root.screenNameKey)

    readonly property var look: root.options.lookFor(root.screenNameKey, root.launcherOpen ? "launcher" : root.taskViewOpen ? "taskView" : "", root.services.power.saver || root.services.power.profile === "power-saver")
    readonly property bool plainLook: root.look.look === "normal" || root.look.look === "acrylic"
    readonly property bool styleDark: String(root.tokens?.mode ?? "dark") !== "light"
    readonly property bool dark: root.options.darkOn(root.screenNameKey, root.look, root.styleDark)

    property bool taskViewOpen: false
    property bool launcherOpen: false
    readonly property bool recording: root.services.capture.marks.length > 0

    readonly property var wm: root.services.wm
    readonly property int activeDesktop: root.wm.activeWorkspaceFor(root.screenNameKey) || 1
    readonly property var desktops: root.wm.desktopsFor(root.screenNameKey).map(d => d.id).slice(0, 10)
    readonly property var occupied: root.wm.toplevels.map(w => w.workspaceId)
    readonly property string activeWindowTitle: {
        const open = root.wm.toplevels.filter(w => !w.isMinimized);
        const shown = open.find(w => w.activated && (!w.monitor || w.monitor === root.screenNameKey)) ?? open.find(w => w.workspaceId === root.activeDesktop);
        if (!shown)
            return "";
        const title = shown.title.trim();
        const program = shown.displayName && shown.displayName !== shown.appId ? shown.displayName : shown.appId.split(".").pop();
        return program && title && title.toLowerCase() !== program.toLowerCase() ? `${program} · ${title}` : title || program;
    }

    readonly property bool clock24: !root.options.get("hours12")
    readonly property bool seconds: Boolean(root.options.get("seconds"))
    readonly property date now: root.seconds ? secondClock.date : root.services.clock.date

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    function toggle(slot: string): void {
        root.bus.toggle(slot, root.screenNameKey);
    }

    function stepDesktop(by: int): void {
        const n = root.desktops.length;
        if (n > 0)
            root.wm.focusWorkspace(root.desktops[(Math.max(0, root.desktops.indexOf(root.activeDesktop)) + by + n) % n], root.screenNameKey);
    }

    function openMenu(at: point, entries: var): void {
        barMenu.open(pill, root.vert ? pill.width + 6 : at.x, root.vert ? at.y : pill.height + 6, entries);
    }

    readonly property alias ground: pill
    readonly property alias colours: tones
    readonly property alias menuOpen: barMenu.active
    readonly property real stageWidth: stage.width

    function partAt(x: real, y: real): string {
        let item = pill;
        let at = root.vert ? Qt.point(pill.width / 2, y) : Qt.point(x, pill.height / 2);
        let part = "bar";
        for (let next = item.childAt(at.x, at.y); next; next = item.childAt(at.x, at.y)) {
            at = item.mapToItem(next, at.x, at.y);
            item = next;
            if (item.objectName.startsWith("menu:"))
                part = item.objectName.slice(5);
        }
        return part;
    }

    SystemClock {
        id: secondClock

        enabled: root.seconds && root.shown && root.committed && !root.services.session.locked
        precision: SystemClock.Seconds
    }

    visible: root.committed
    color: "transparent"
    implicitWidth: root.reservedSize
    implicitHeight: root.reservedSize

    anchors {
        top: true
        left: true
        right: !root.vert
        bottom: root.vert
    }

    WlrLayershell.namespace: "muda-proto-bar-nothing"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusionMode: ExclusionMode.Normal
    WlrLayershell.exclusiveZone: root.reportedExclusiveZone

    Component.onCompleted: root.launcherOpen = root.bus.isOpen("launcher", root.screenNameKey)

    Skin {
        tokens: root.tokens
        services: root.services
    }

    GlyphPalette {
        id: tones

        tokens: root.dark === root.styleDark ? root.tokens : Object.assign({}, root.tokens, { mode: root.dark ? "dark" : "light" })
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (screenName !== "" && screenName !== root.screenNameKey)
                return;
            if (isOpen)
                signs.hideTip();
            if (slot === "taskView")
                root.taskViewOpen = isOpen;
            else if (slot === "launcher")
                root.launcherOpen = isOpen;
        }
    }

    Stage {
        id: stage

        screen: root.screen

        Rectangle {
            id: pill

            x: root.margin
            y: root.margin
            width: root.vert ? root.thickness : parent.width - root.margin * 2
            height: root.vert ? parent.height - root.margin * 2 : root.thickness
            radius: root.corner
            visible: root.shown
            color: {
                if (root.plainLook)
                    return tones.s1;
                const c = Qt.color(root.look.color);
                return Theme.fade(c, root.look.look === "clear" ? 0 : root.look.look === "opaque" ? 1 : root.look.strength);
            }
            border { width: root.options.get("line") === false ? 0 : 1; color: tones.s2 }

            Notch {
                onNotch: d => root.stepDesktop(-d)
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onClicked: event => root.openMenu(Qt.point(event.x, event.y),
                    Menu.items(root.partAt(event.x, event.y), root.services, root.screenNameKey, { taskView: () => root.toggle("taskView") }))
            }

            GlyphMenu {
                id: barMenu

                pal: tones
                side: root.side
                onActiveChanged: signs.hideTip()
            }

            Item {
                id: mark

                x: root.vert ? (parent.width - width) / 2 : 18
                y: root.vert ? 18 : (parent.height - height) / 2
                width: 34
                height: 34

                Ring { anchors.fill: parent; n: 16; dot: 3; animate: false; on: tones.fg; off: tones.s3 }
                Rectangle {
                    anchors.centerIn: parent
                    width: 9
                    height: 9
                    radius: 4.5
                    color: !root.recording ? tones.fg : Qt.colorEqual(tones.accent, tones.fg) ? tones.danger : tones.accent
                }
                HoverHandler {
                    cursorShape: Qt.PointingHandCursor
                    onHoveredChanged: root.bus.emit("slot.soon", root.screenNameKey, { slot: "launcher", soon: hovered })
                }
                TapHandler { onTapped: root.toggle("launcher") }
            }

            Pile {
                id: ws

                x: root.vert ? (parent.width - width) / 2 : mark.x + mark.width + 24
                y: root.vert ? mark.y + mark.height + 24 : (parent.height - height) / 2
                spacing: 8

                Repeater {
                    model: Math.max(6, root.desktops.length)

                    Rectangle {
                        id: dot

                        required property int index
                        readonly property int desktop: root.desktops[dot.index] ?? 0
                        readonly property bool on: dot.desktop === root.activeDesktop
                        property real len: dot.on ? 28 : 8

                        width: root.vert ? 8 : dot.len
                        height: root.vert ? dot.len : 8
                        radius: 4
                        color: dot.on ? tones.fg : root.occupied.includes(dot.desktop) ? tones.grey : tones.s3
                        Behavior on len { enabled: Theme.moving; NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }
                        Behavior on color { enabled: Theme.moving; ColorAnimation { duration: Theme.t } }
                        MouseArea {
                            anchors { fill: parent; margins: -6 }
                            cursorShape: Qt.PointingHandCursor
                            onClicked: dot.desktop > 0 ? root.wm.focusWorkspace(dot.desktop, root.screenNameKey) : root.wm.newDesktop(root.screenNameKey)
                        }
                    }
                }
            }

            Programs {
                id: programs

                bar: root
                room: root.vert ? clk.y - ws.y - ws.height - 48 : clk.x - ws.x - ws.width - 48
                x: root.vert ? (parent.width - width) / 2 : ws.x + ws.width + 24
                y: root.vert ? ws.y + ws.height + 24 : (parent.height - height) / 2
            }

            Item {
                readonly property real start: programs.shownKeys.length > 0 ? 24 : 0

                x: root.vert ? (parent.width - width) / 2 : programs.x + programs.width + start
                y: root.vert ? programs.y + programs.height + start : (parent.height - height) / 2
                width: root.vert ? 20 : Math.max(0, clk.x - 24 - x)
                height: root.vert ? Math.max(0, clk.y - 24 - y) : 20
                visible: (root.vert ? height : width) > 90
                clip: true

                Lb {
                    x: (parent.width - width) / 2
                    y: (parent.height - height) / 2
                    width: root.vert ? parent.height : parent.width
                    rotation: root.vert ? 90 : 0
                    elide: Text.ElideRight
                    text: root.activeWindowTitle
                    color: tones.grey
                    px: 11
                }
            }

            Pile {
                id: clk

                objectName: "menu:clock"
                anchors.centerIn: parent

                TapHandler { onTapped: root.toggle("notifications") }
                HoverHandler { cursorShape: Qt.PointingHandCursor }

                Item {
                    visible: root.vert && !root.clock24
                    width: 34
                    height: 24

                    Rectangle {
                        width: parent.width
                        height: 16
                        radius: 8
                        color: tones.s2
                        Lb { anchors.centerIn: parent; text: Qt.formatTime(root.now, "AP"); color: tones.fg; px: 10 }
                    }
                }
                Num { text: root.vert ? Theme.hh(root.now).padStart(2, "0") : Theme.hh(root.now); color: tones.fg; font.pixelSize: 30 }
                Num { visible: !root.vert; text: ":"; color: tones.fg; font.pixelSize: 30 }
                Num { text: Qt.formatTime(root.now, "mm"); color: tones.fg; font.pixelSize: 30 }
                Num { visible: !root.vert && root.seconds; text: ":"; color: tones.grey; font.pixelSize: 30 }
                Num { visible: root.seconds; text: Qt.formatTime(root.now, "ss"); color: tones.grey; font.pixelSize: 30 }
                Lb { visible: !root.vert && !root.clock24; leftPadding: 8; text: Qt.formatTime(root.now, "AP"); color: tones.fg; px: 10 }
                Lb {
                    topPadding: root.vert ? 8 : 0
                    leftPadding: root.vert ? 0 : 12
                    width: root.vert ? pill.width - 8 : undefined
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: root.vert ? Text.WordWrap : Text.NoWrap
                    text: Qt.locale(root.services.i18n.locale).toString(root.now, "ddd d").replace(".", "")
                    color: tones.grey
                    px: 10
                }
            }

            BarSigns {
                id: signs

                bar: root
                power: powerCard
                x: root.vert ? (parent.width - width) / 2 : parent.width - width - 22
                y: root.vert ? parent.height - height - 22 : (parent.height - height) / 2
            }
        }
    }

    PowerCard {
        id: powerCard

        bar: root
        sign: signs.powerSign
        brightnessHint: signs.dims && !signs.onMode
    }
}
