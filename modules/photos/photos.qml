//@ pragma UseQApplication
//@ pragma AppId muda-photos
//@ pragma ShellId muda-photos
// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at "Import photos and videos" of Windows 11 and the import of digiKam; photos.py does the work
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import Quickshell.Io
import "kit"

ShellRoot {
    Frame {
        id: window

        property string step: "look"
        property int found: 0
        property int checked: 0
        property var photos: []
        property var left: ({})
        property int there: 0
        property real free: 0
        property string order: "month"
        property string folder: ""
        property bool deletes: false
        property bool deleting: false
        property int done: 0
        property int of: 0
        property real share: 0
        property string failed: ""
        property bool again: false
        readonly property bool emptyHanded: window.step === "look" ? window.failed !== "" : window.step === "choose" && window.photos.length === 0
        property var result: null
        readonly property var chosen: window.photos.filter(p => !window.left[p.n])
        readonly property real bytes: window.chosen.reduce((sum, p) => sum + p.size, 0)
        readonly property bool fits: window.bytes < window.free
        readonly property bool ready: window.step === "choose" && window.chosen.length > 0 && window.fits
        readonly property var orders: [
            { key: "month", text: tr("A folder for each month"), about: `${Qt.formatDate(new Date(), "yyyy-MM")}, ${tr("by when they were taken")}` },
            { key: "day", text: tr("A folder for each day"), about: `${Qt.formatDate(new Date(), "yyyy-MM-dd")}, ${tr("by when they were taken")}` },
            { key: "one", text: tr("All in one"), about: tr("Straight into Pictures") }
        ]

        signal small(n: int, path: string, turn: int)

        function heading(): string {
            const count = window.photos.length;
            if (window.step === "look")
                return window.failed ? window.tr("The photos cannot be read") : window.tr("Looking for new photos...");
            if (window.step === "bring")
                return window.tr("Bringing them over...");
            if (window.step === "done")
                return window.result.stopped ? window.tr("Stopped") : window.result.gone ? window.tr("The device was taken out") : window.result.error ? window.tr("Not all photos came over") : window.tr("The photos are here");
            return count === 0 ? window.tr("Nothing new") : count === 1 ? window.tr("1 new photo or film") : window.tr("%1 new photos and films").arg(count);
        }

        function about(): string {
            if (window.step === "look")
                return window.failed || (window.checked > 0 ? window.tr("Comparing with your pictures: %1 of %2").arg(window.checked).arg(window.found) : window.found > 0 ? window.tr("%1 found").arg(window.found) : "");
            if (window.step === "bring")
                return window.tr("You can close this window, it goes on.");
            if (window.step === "done")
                return window.outcome();
            const before = window.there > 0 ? window.tr("%1 are in Pictures already.").arg(window.there) : "";
            if (window.photos.length > 0)
                return before;
            return before || window.tr("There are no photos on it. A phone must be unlocked and allow this computer to see its files.");
        }

        function outcome(): string {
            const r = window.result;
            return [
                r.brought === 1 ? window.tr("1 is in Pictures now.") : window.tr("%1 are in Pictures now.").arg(r.brought),
                r.deleted > 0 ? window.tr("%1 were deleted from the device.").arg(r.deleted) : "",
                r.kept ? window.tr("Nothing was deleted from the device.") : "",
                r.failed > 0 ? window.tr("%1 could not be read.").arg(r.failed) : "",
                r.gone || r.stopped ? window.tr("The rest comes the next time.") : "",
                r.error,
                r.why
            ].filter(Boolean).join(" ");
        }

        function tick(n: int): void {
            window.left = Object.assign({}, window.left, { [n]: !window.left[n] });
        }

        function tickAll(): void {
            const none = window.chosen.length === window.photos.length;
            window.left = none ? window.photos.reduce((left, p) => Object.assign(left, { [p.n]: true }), {}) : {};
        }

        function heard(said: var): void {
            if (said.thumb !== undefined) {
                window.small(said.thumb, said.path, said.turn);
            } else if (said.list) {
                window.photos = said.list;
                window.there = said.there;
                window.free = said.free;
                window.order = said.order;
                window.folder = said.folder;
                window.deletes = said.deletes;
                window.step = "choose";
            } else if (said.ended) {
                window.result = said;
                window.step = "done";
            } else if (said.done !== undefined) {
                window.done = said.done;
                window.of = said.of;
                window.share = said.share;
            } else if (said.checked !== undefined) {
                window.checked = said.checked;
                window.found = said.of;
            } else if (said.found !== undefined) {
                window.found = said.found;
            } else if (said.error) {
                window.failed = said.error;
            }
        }

        function tell(what: var): void {
            engine.write(`${JSON.stringify(what)}\n`);
        }

        function bring(): void {
            if (!window.ready)
                return;
            window.done = 0;
            window.of = window.chosen.length;
            window.share = 0;
            window.step = "bring";
            window.tell({ bring: window.chosen.map(p => p.n), order: window.order, delete: window.deleting });
        }

        function startLooking(): void {
            window.again = false;
            window.failed = "";
            window.found = 0;
            window.checked = 0;
            window.step = "look";
            engine.stdinEnabled = true;
            engine.running = true;
        }

        function lookAgain(): void {
            if (!engine.running)
                return window.startLooking();
            window.again = true;
            engine.stdinEnabled = false;
        }

        function openFolder(): void {
            Quickshell.execDetached([Quickshell.shellPath("../files/open"), window.result?.folder ?? window.folder]);
            Qt.quit();
        }

        name: tr("Bring photos over")
        iconName: "camera-photo"
        implicitWidth: 860
        implicitHeight: Math.min(680, (screen?.height ?? 1080) - 120)
        minimumSize: Qt.size(560, 440)

        Process {
            id: engine

            readonly property list<string> outlivesWindow: ["setsid", "--fork", "--wait"]

            command: [...outlivesWindow, "python3", "-B", Quickshell.shellPath("photos.py"), Quickshell.env("MUDA_PHOTOS") || ""]
            running: true
            stdinEnabled: true
            stdout: SplitParser {
                onRead: line => {
                    const said = Json.read(line, null, "photos");
                    if (said)
                        window.heard(said);
                }
            }
            onExited: {
                if (window.again)
                    window.startLooking();
                else if (["look", "bring"].includes(window.step) && !window.failed) {
                    window.step = "look";
                    window.failed = window.tr("Something went wrong. Take the device out, put it in and try again.");
                }
            }
        }

        Column {
            id: head

            x: 20
            y: 12
            width: parent.width - 40
            spacing: 4

            Words {
                width: parent.width
                ui: window
                size: 20
                strong: true
                text: window.heading()
            }
            Words {
                width: parent.width
                ui: window
                size: 14
                wrapMode: Text.Wrap
                maximumLineCount: 4
                color: window.failed || window.result?.error ? window.look.bad : window.dim
                text: window.about()
            }
        }

        GridView {
            id: grid

            readonly property int columns: Math.max(1, Math.floor(width / 132))

            anchors.top: head.bottom
            anchors.topMargin: 12
            anchors.left: parent.left
            anchors.leftMargin: 20
            anchors.right: side.left
            anchors.rightMargin: 12
            anchors.bottom: foot.top
            visible: window.step === "choose" && window.photos.length > 0
            clip: true
            cellWidth: Math.floor(width / columns)
            cellHeight: 128
            boundsBehavior: Flickable.StopAtBounds
            activeFocusOnTab: true
            keyNavigationEnabled: true
            model: window.photos
            Keys.onSpacePressed: {
                if (currentIndex >= 0)
                    window.tick(window.photos[currentIndex].n);
            }

            delegate: Item {
                id: tile

                required property var modelData
                required property int index
                readonly property bool on: !window.left[modelData.n]
                property string picture: ""
                property int turn: 0

                width: grid.cellWidth
                height: grid.cellHeight
                Component.onCompleted: window.tell({ thumb: tile.modelData.n })

                Connections {
                    target: window

                    function onSmall(n: int, path: string, turn: int): void {
                        if (n !== tile.modelData.n)
                            return;
                        tile.turn = turn;
                        tile.picture = path;
                    }
                }

                Rectangle {
                    id: card

                    anchors.fill: parent
                    anchors.margins: 3
                    radius: 4
                    color: mouse.containsMouse ? window.hover : window.control
                    border.width: tile.GridView.isCurrentItem && grid.activeFocus ? 2 : 0
                    border.color: window.accentColor

                    Item {
                        id: frame

                        x: 4
                        y: 4
                        width: parent.width - 8
                        height: parent.height - 28
                        clip: true
                        opacity: tile.on ? 1 : 0.4

                        Image {
                            readonly property bool upright: tile.turn % 180 !== 0

                            anchors.centerIn: parent
                            width: upright ? parent.height : parent.width
                            height: upright ? parent.width : parent.height
                            rotation: tile.turn
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            cache: false
                            sourceSize: Qt.size(320, 320)
                            source: tile.picture ? `file://${tile.picture.split("/").map(encodeURIComponent).join("/")}` : ""
                        }
                        Words {
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            visible: tile.modelData.film
                            ui: window
                            strong: true
                            text: window.tr("Film")
                        }
                    }
                    Words {
                        x: 6
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        width: parent.width - 12
                        ui: window
                        elide: Text.ElideMiddle
                        text: tile.modelData.name
                    }
                    Rectangle {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 6
                        width: 18
                        height: 18
                        radius: 4
                        color: tile.on ? window.accentColor : window.control
                        border.color: tile.on ? color : window.dim

                        Icon {
                            anchors.centerIn: parent
                            visible: tile.on
                            size: 12
                            name: "check"
                            color: window.accentInk
                        }
                    }
                    MouseArea {
                        id: mouse

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            grid.currentIndex = tile.index;
                            window.tick(tile.modelData.n);
                        }
                    }
                }
            }

            ScrollBar.vertical: Bar {
                ui: window
            }
        }

        Column {
            id: side

            anchors.top: grid.top
            anchors.right: parent.right
            anchors.rightMargin: 12
            width: 260
            visible: grid.visible
            spacing: 4

            Words {
                x: 8
                ui: window
                size: 14
                strong: true
                text: window.tr("Into Pictures")
            }
            Repeater {
                model: window.orders

                Choice {
                    required property var modelData

                    width: side.width
                    ui: window
                    round: true
                    on: window.order === modelData.key
                    text: modelData.text
                    about: modelData.about
                    onChosen: window.order = modelData.key
                }
            }
            Words {
                x: 8
                topPadding: 12
                ui: window
                size: 14
                strong: true
                text: window.tr("Afterwards")
                visible: window.deletes
            }
            Choice {
                width: side.width
                enabled: window.deletes
                visible: window.deletes
                ui: window
                on: window.deleting
                text: window.tr("Delete them from the device")
                about: window.deletes ? window.tr("Each one only after it was read back from this computer and is the same") : window.tr("The card is locked against writing")
                onChosen: window.deleting = !window.deleting
            }
        }

        Column {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 20
            anchors.verticalCenter: parent.verticalCenter
            visible: window.step === "bring"
            spacing: 8

            Progress {
                width: parent.width
                ui: window
                share: window.share
            }
            Words {
                width: parent.width
                ui: window
                size: 14
                text: `${Math.floor(100 * window.share)} % · ${window.tr("%1 of %2").arg(window.done).arg(window.of)}`
            }
        }

        Item {
            id: foot

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 64

            Words {
                anchors.left: parent.left
                anchors.leftMargin: 20
                anchors.right: buttons.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                visible: grid.visible
                ui: window
                size: 14
                color: window.fits ? window.text : window.look.bad
                text: window.fits ? `${window.tr("%1 chosen").arg(window.chosen.length)} · ${Size.words(window.bytes)}` : window.tr("%1 are needed, %2 are free on this computer").arg(Size.words(window.bytes)).arg(Size.words(window.free))
            }

            Row {
                id: buttons

                anchors.right: parent.right
                anchors.rightMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                Push {
                    visible: grid.visible
                    ui: window
                    text: window.chosen.length === window.photos.length ? window.tr("Choose none") : window.tr("Choose all")
                    onClicked: window.tickAll()
                }
                Push {
                    visible: grid.visible
                    enabled: window.ready
                    ui: window
                    first: true
                    text: window.deleting ? window.tr("Bring over and delete") : window.tr("Bring them over")
                    onClicked: window.bring()
                }
                Push {
                    visible: window.step === "bring"
                    ui: window
                    text: window.tr("Stop")
                    onClicked: window.tell({ stop: true })
                }
                Push {
                    visible: window.step === "done" && window.result.brought > 0
                    ui: window
                    first: true
                    text: window.tr("Open")
                    onClicked: window.openFolder()
                }
                Push {
                    visible: window.emptyHanded
                    enabled: !window.again
                    ui: window
                    first: true
                    text: window.tr("Try again")
                    onClicked: window.lookAgain()
                }
                Push {
                    ui: window
                    text: window.tr("Close")
                    onClicked: Qt.quit()
                }
            }
        }

        Shortcut {
            sequence: "Escape"
            onActivated: Qt.quit()
        }
        Shortcut {
            sequence: "Return"
            enabled: grid.activeFocus
            onActivated: window.bring()
        }
    }
}
