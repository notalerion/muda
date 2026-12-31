// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/wall/Walls.qml (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../styles/nothing/glyph"
import "../../../styles/nothing/settings" as Settings

Stage {
    id: root

    required property var services
    property real t: 1
    signal closed

    readonly property var service: root.services.wallpaper
    readonly property var options: root.services.taskbar
    readonly property string screenName: root.screen?.name ?? ""
    readonly property bool upright: root.height > root.width
    readonly property real line: root.height - 230

    readonly property var looks: ["dots", "vivid", "mono", "color"]
    readonly property var shapes: ["", "landscape", "portrait"]
    readonly property string own: ""
    readonly property string live: {
        const path = root.service.forScreen(root.screenName);
        return root.service.isShipped(path) ? root.own : path;
    }
    readonly property var folders: ["", ...new Set(root.service.entries.map(e => e.category).filter(c => c !== ""))]

    property string query: ""
    property string folder: ""
    property string shape: ""
    readonly property var files: root.service.search(root.query)
        .filter(e => (root.folder === "" || e.category === root.folder) && (root.shape === "" || e.orientation === root.shape))
        .map(e => e.path)
    readonly property bool searching: root.query !== "" || root.folder !== "" || root.shape !== ""
    readonly property var list: [...(root.searching ? [] : [root.own]), ...(root.searching || root.live === root.own || root.files.includes(root.live) ? [] : [root.live]), ...root.files]

    property string pick: root.own
    readonly property int sel: Math.max(0, root.list.indexOf(root.pick))
    property string view: root.own
    property string look: "dots"
    property int pitch: 10
    property int bright: 85
    property bool onlyHere: false
    readonly property bool dimmable: root.look !== "color"

    function tr(text: string): string {
        return root.services.i18n?.tr(text) ?? text;
    }

    function name(path: string): string {
        const brought = root.service.collection.find(c => c.path === path);
        if (brought)
            return root.tr(brought.name) + (!brought.offered ? "" : root.service.coming.includes(path) ? ` · ${root.tr("downloading")}` : ` · ↓ ${Math.ceil(brought.size / 1e6)} MB`);
        return path === root.own ? root.tr("nothing") : path.slice(path.lastIndexOf("/") + 1).replace(/\.[^.]+$/, "");
    }

    function go(by: int): void {
        if (root.list.length > 0)
            root.pick = root.list[Math.max(0, Math.min(root.list.length - 1, root.sel + by))];
    }

    function next(from: var, now: var, by: int): var {
        return from[(from.indexOf(now) + by + from.length) % from.length];
    }

    function apply(): void {
        if (!root.list.includes(root.pick))
            return;
        root.options.set("wallLook", root.look);
        root.options.set("wallPitch", root.pitch);
        root.options.set("wallBright", root.bright);
        if (!root.onlyHere) {
            for (const s of Quickshell.screens.filter(s => root.service.hasScreenOverride(s.name)))
                root.service.clearScreen(s.name, false);
        }
        root.service.setWallpaper(root.pick === root.own ? root.service.shipped : root.pick, root.onlyHere ? root.screenName : "", true);
        root.closed();
    }

    function movePicture(): void {
        root.apply();
        root.services.widgets.engine.adjusting = true;
    }

    property real pos: root.sel
    Behavior on pos {
        NumberAnimation {
            duration: Theme.t
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.glide
        }
    }

    function size(d: real): real {
        const far = Math.abs(d);
        return far < 1 ? 190 - 62 * far : Math.max(64, 128 - (far - 1) * 12);
    }
    readonly property var at: {
        const a = [0];
        for (let k = 1; k <= 10; k++)
            a.push(a[k - 1] + (root.size(k - 1) + root.size(k)) / 2 + (k === 1 ? 44 : 22));
        return a;
    }
    function off(d: real): real {
        const a = Math.min(Math.abs(d), 9), k = Math.floor(a), x = root.at[k] + (root.at[k + 1] - root.at[k]) * (a - k);
        return d < 0 ? -x : x;
    }

    opacity: root.t
    focus: true
    onPickChanged: settle.restart()
    onListChanged: {
        if (root.list.length > 0 && !root.list.includes(root.pick))
            root.pick = root.list[0];
    }
    Component.onCompleted: {
        root.look = root.options.get("wallLook");
        root.pitch = root.options.get("wallPitch");
        root.bright = root.options.get("wallBright");
        root.onlyHere = Quickshell.screens.length > 1 && root.service.hasScreenOverride(root.screenName);
        root.pick = root.live;
        root.view = root.live;
        settle.stop();
        root.forceActiveFocus();
    }

    Keys.onPressed: event => {
        const up = event.key === Qt.Key_Up, down = event.key === Qt.Key_Down;
        if (event.key === Qt.Key_Left || event.key === Qt.Key_H)
            root.go(-1);
        else if (event.key === Qt.Key_Right || event.key === Qt.Key_L)
            root.go(1);
        else if (event.key === Qt.Key_Home)
            root.go(-root.list.length);
        else if (event.key === Qt.Key_End)
            root.go(root.list.length);
        else if (event.key === Qt.Key_Tab)
            root.look = root.next(root.looks, root.look, 1);
        else if (event.key === Qt.Key_Backtab)
            root.look = root.next(root.looks, root.look, -1);
        else if ((up || down) && event.modifiers & Qt.ShiftModifier)
            root.bright = Math.max(10, Math.min(100, root.bright + (up ? 5 : -5)));
        else if (up || down)
            root.pitch = Math.max(4, Math.min(32, root.pitch + (up ? 1 : -1)));
        else if (event.key === Qt.Key_R)
            root.go(Math.floor(Math.random() * root.list.length) - root.sel);
        else if (event.key === Qt.Key_S && Quickshell.screens.length > 1)
            root.onlyHere = !root.onlyHere;
        else if (event.key === Qt.Key_Slash || event.key === Qt.Key_F && event.modifiers & Qt.ControlModifier)
            search.input.forceActiveFocus();
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
            root.apply();
        else if (event.key === Qt.Key_Escape)
            root.closed();
        else
            return;
        event.accepted = true;
    }

    Timer {
        id: settle

        interval: 160
        onTriggered: root.view = root.pick
    }

    Rectangle { anchors.fill: parent; color: Theme.bg }
    Image {
        anchors.fill: parent
        visible: !wall.opaque
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        source: Theme.url(root.upright ? root.service.shipped.replace("-landscape.", "-portrait.") : root.service.shipped)
    }
    Wall {
        id: wall

        anchors.fill: parent
        path: root.view === root.own ? "" : root.service.stillOf(root.view)
        look: Theme.looks.indexOf(root.look)
        pitch: root.pitch
        bright: root.dimmable ? root.bright / 100 : 1
        origin: Qt.point(width / 2, root.line)
    }

    MouseArea {
        property real turned: 0

        anchors.fill: parent
        onClicked: root.forceActiveFocus()
        onWheel: wheel => {
            turned += wheel.angleDelta.y || wheel.angleDelta.x;
            const steps = Math.trunc(turned / 120);
            turned -= steps * 120;
            root.go(-steps);
        }
    }

    Rectangle {
        width: parent.width
        height: 380
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.fade(Theme.bg, 0.85) }
            GradientStop { position: 1; color: Theme.fade(Theme.bg, 0) }
        }
    }
    Rectangle {
        y: parent.height - height
        width: parent.width
        height: 460
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.fade(Theme.bg, 0) }
            GradientStop { position: 1; color: Theme.fade(Theme.bg, 0.9) }
        }
    }

    Column {
        id: title

        x: 150 - 30 * (1 - root.t)
        y: 110

        Lb { text: `${root.tr("wallpaper")} · ${root.files.length} · ${root.service.folder.split("/").pop()}` }
        Row {
            topPadding: 18
            spacing: 10

            Num { id: number; text: String(root.list.length > 0 ? root.sel : 0).padStart(2, "0"); font.pixelSize: 150 }
            Num { anchors.baseline: number.baseline; text: "/" + String(Math.max(0, root.list.length - 1)).padStart(2, "0"); font.pixelSize: 54; color: Theme.mute }
        }
        Lb {
            topPadding: 22
            width: Math.min(700, root.width - 300)
            elide: Text.ElideRight
            text: root.list.length === 0 ? root.tr("No picture with this name") : root.name(root.pick)
            px: 14
            color: Theme.fg
        }
        Lb {
            visible: root.service.trouble
            topPadding: 14
            text: root.tr("The wallpaper could not be downloaded")
            color: Theme.accent
        }
        Lb {
            visible: root.service.entries.length === 0
            topPadding: 14
            width: Math.min(700, root.width - 300)
            wrapMode: Text.WordWrap
            text: root.tr("Put pictures or films into this folder and they are here: %1").replace("%1", root.service.folder)
        }
        Item { width: 1; height: 26 }
        SearchPill {
            id: search

            width: 440
            input.focus: false
            hint: root.tr("search")
            onTextChanged: root.query = text
            Keys.onPressed: event => {
                event.accepted = true;
                if (event.key === Qt.Key_Escape)
                    search.text = "";
                if ([Qt.Key_Escape, Qt.Key_Down, Qt.Key_Tab, Qt.Key_Return, Qt.Key_Enter].includes(event.key))
                    root.forceActiveFocus();
            }
        }
    }

    Column {
        id: controls

        x: root.upright ? title.x : root.width - width - 150 + 30 * (1 - root.t)
        y: root.upright ? title.y + title.height + 40 : 110
        spacing: 30

        readonly property real side: root.upright ? 0 : 1

        Pick {
            x: (controls.width - width) * controls.side
            visible: Quickshell.screens.length > 1
            label: root.tr("for")
            opts: [root.tr("all"), root.screenName]
            cur: root.onlyHere ? 1 : 0
            onPicked: index => root.onlyHere = index === 1
        }
        Pick {
            x: (controls.width - width) * controls.side
            label: root.tr("look")
            opts: root.looks.map(l => root.tr(l))
            cur: root.looks.indexOf(root.look)
            onPicked: index => root.look = root.looks[index]
        }
        Row {
            x: (controls.width - width) * controls.side
            spacing: 36

            Turn {
                label: root.tr("dot · px")
                from: 4
                to: 32
                stride: 1
                enabled: root.look === "dots" || root.look === "vivid"
                value: root.pitch
                onMoved: v => root.pitch = v
            }
            Turn {
                label: root.tr("light · %")
                from: 10
                to: 100
                step: 5
                enabled: root.dimmable
                value: root.bright
                onMoved: v => root.bright = v
            }
        }
        Pill {
            x: (controls.width - width) * controls.side

            Chip {
                text: root.tr("random")
                onTapped: root.go(Math.floor(Math.random() * root.list.length) - root.sel)
            }
            Chip {
                visible: root.folders.length > 1
                text: root.folder || root.tr("all folders")
                on: root.folder !== ""
                onTapped: root.folder = root.next(root.folders, root.folder, 1)
            }
            Chip {
                text: root.tr(root.shape || "any ratio")
                on: root.shape !== ""
                onTapped: root.shape = root.next(root.shapes, root.shape, 1)
            }
            Chip {
                visible: root.service.offered.length > 0
                text: root.service.coming.length > 0 ? root.tr("downloading") : `${root.tr("get all")} · ${Math.ceil(root.service.offeredSize / 1e6)} MB`
                on: root.service.coming.length > 0
                onTapped: root.service.fetchAll()
            }
            Chip {
                visible: !root.dimmable
                text: root.tr("move picture")
                onTapped: root.movePicture()
            }
        }
    }

    Ring {
        x: root.width / 2 - width / 2
        y: root.line - height / 2
        width: root.size(0) + 36
        height: width
        n: 60
        dot: 4
        f: root.list.length > 1 ? root.sel / (root.list.length - 1) : 0
    }

    Repeater {
        model: 15

        Item {
            id: thumb

            required property int index
            readonly property int place: {
                const base = Math.round(root.pos) - 7;
                return base + ((thumb.index - base) % 15 + 15) % 15;
            }
            readonly property bool valid: thumb.place >= 0 && thumb.place < root.list.length
            readonly property string path: thumb.valid ? root.list[thumb.place] : ""
            readonly property real d: thumb.place - root.pos

            visible: thumb.valid && Math.abs(thumb.d) < 7.5
            x: root.width / 2 + root.off(thumb.d) - 95
            y: root.line - 95
            width: 190
            height: 190
            scale: root.size(thumb.d) / 190
            opacity: 1 - Math.abs(thumb.d) * 0.12

            Loader {
                anchors.fill: parent
                active: thumb.visible && thumb.path !== root.own
                sourceComponent: Art {
                    url: Theme.url(root.service.thumbOf(thumb.path))
                    step: 6
                    thumbSize: Qt.size(190, 190)
                }
            }
            Rectangle {
                visible: thumb.valid && thumb.path === root.own
                anchors.fill: parent
                radius: width / 2
                color: Theme.bg
                border { width: 1; color: Theme.s3 }

                Lb { anchors.centerIn: parent; text: root.tr("nothing") }
            }
            Rectangle {
                visible: thumb.valid && thumb.path === root.live
                anchors { horizontalCenter: parent.horizontalCenter; top: parent.bottom; topMargin: thumb.place === root.sel ? 36 : 22 }
                width: 10
                height: 10
                radius: 5
                color: Theme.accent
            }
            Tap {
                activeFocusOnTab: false
                onTapped: {
                    if (thumb.place === root.sel)
                        root.apply();
                    else
                        root.pick = thumb.path;
                }
            }
        }
    }

    Row {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 56 }
        spacing: 34

        Lb { text: root.tr("←→ browse") }
        Lb { text: root.tr("tab look") }
        Lb { text: root.tr("↑↓ dot size") }
        Lb { text: root.tr("shift ↑↓ light") }
        Lb { text: root.tr("/ search") }
        Lb { visible: Quickshell.screens.length > 1; text: root.tr("s screen") }
        Lb { text: root.tr("↵ set"); Tap { ring: false; activeFocusOnTab: false; onTapped: root.apply() } }
        Lb { text: root.tr("esc back"); Tap { ring: false; activeFocusOnTab: false; onTapped: root.closed() } }
    }

    component Turn: Settings.Dial {
        size: 120
        kit: ({ fg: Theme.fg, trackBg: Theme.s3, ink: Theme.ink, subfg: Theme.grey })
    }
}
