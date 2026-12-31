// SPDX-License-Identifier: GPL-3.0-or-later
// Drag the wallpaper of each screen to the part that should be seen, wheel to come closer. The same in every style.
pragma ComponentBehavior: Bound

import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Wayland
import "../kit"

Variants {
    id: root

    required property var engine
    readonly property var walls: root.engine.services.wallpaper

    signal save

    model: Quickshell.screens

    delegate: PanelWindow {
        id: win

        required property ShellScreen modelData
        property var draft: root.walls.fitOf(win.modelData.name, win.path) ?? ({ x: 0.5, y: 0.5, zoom: 1 })
        property bool changed: false
        property bool chosen: true // false: back to what is shown without a choice
        readonly property var look: root.engine.look
        readonly property var picture: ground.item
        readonly property string path: win.picture?.source ?? ""
        readonly property real aspect: {
            const film = player.metaData.value(MediaMetaData.Resolution);
            if (film?.width > 0 && film?.height > 0)
                return film.width / film.height;
            return still.status === Image.Ready ? still.implicitWidth / still.implicitHeight : root.walls.fitOf(win.modelData.name, win.path)?.aspect ?? 0;
        }

        function change(x: real, y: real, zoom: real): void {
            const part = v => Math.max(0, Math.min(1, v));
            win.changed = true;
            win.chosen = true;
            win.draft = { x: part(x), y: part(y), zoom: Math.max(1, Math.min(4, zoom)) };
        }

        function reset(): void {
            const auto = root.walls.autoFit(win.modelData.name, win.path);
            win.change(auto?.x ?? 0.5, auto?.y ?? 0.5, 1);
            win.chosen = false;
        }

        // px, py: the point that stays where it is
        function zoomAt(by: real, px: real, py: real): void {
            const old = win.picture.zoom, zoom = Math.max(1, Math.min(4, old * by));
            const spareX = win.picture.fillWidth * zoom - win.width, spareY = win.picture.fillHeight * zoom - win.height;
            const left = (win.picture.spareX * win.draft.x + px) / old * zoom - px;
            const top = (win.picture.spareY * win.draft.y + py) / old * zoom - py;
            win.change(spareX > 0 ? left / spareX : 0.5, spareY > 0 ? top / spareY : 0.5, zoom);
        }

        screen: win.modelData
        color: "black"
        exclusionMode: ExclusionMode.Ignore
        anchors {
            left: true
            right: true
            top: true
            bottom: true
        }
        WlrLayershell.namespace: "muda-wallpaper-editor"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

        Connections {
            target: root

            function onSave(): void {
                if (!win.changed || win.aspect <= 0)
                    return;
                const d = win.draft;
                root.walls.setFit(win.modelData.name, win.path, !win.chosen ? null : { x: d.x, y: d.y, zoom: d.zoom, aspect: win.aspect });
            }
        }

        // Only to know its shape
        Image {
            id: still

            visible: false
            source: "file://" + win.path.split("/").map(encodeURIComponent).join("/")
            sourceSize.height: 400
            autoTransform: true
            asynchronous: true
        }

        MediaPlayer {
            id: player

            source: still.status === Image.Error ? still.source : ""
        }

        Loader {
            id: ground

            anchors.fill: parent
            sourceComponent: root.walls.picture
            onLoaded: {
                ground.item.screenName = win.modelData.name;
                ground.item.fit = Qt.binding(() => Object.assign({}, win.draft, { aspect: win.aspect }));
            }
        }

        MouseArea {
            id: hand

            property point from
            property point start

            anchors.fill: parent
            cursorShape: hand.pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            onPressed: event => {
                keys.forceActiveFocus();
                hand.from = Qt.point(event.x, event.y);
                hand.start = Qt.point(win.draft.x, win.draft.y);
            }
            onPositionChanged: event => win.change(win.picture.spareX > 0 ? hand.start.x - (event.x - hand.from.x) / win.picture.spareX : 0.5, win.picture.spareY > 0 ? hand.start.y - (event.y - hand.from.y) / win.picture.spareY : 0.5, win.picture.zoom)
            onWheel: event => win.zoomAt(event.angleDelta.y > 0 ? 1.08 : 1 / 1.08, event.x, event.y)
            onDoubleClicked: win.reset()
        }

        Item {
            id: keys

            focus: true
            Keys.onEscapePressed: root.engine.adjusting = false
            Keys.onReturnPressed: root.save()
            Keys.onEnterPressed: root.save()
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 16
            width: row.implicitWidth + 16
            height: 44
            radius: win.look.windows ? 8 : 22
            color: win.look.over
            border.width: 1
            border.color: win.look.line

            MouseArea {
                anchors.fill: parent
            }

            Row {
                id: row

                anchors.centerIn: parent
                spacing: 4

                Txt {
                    height: 28
                    leftPadding: 8
                    rightPadding: 12
                    verticalAlignment: Text.AlignVCenter
                    text: root.engine.tr("Drag to move, scroll to zoom")
                }

                Btn {
                    text: root.engine.tr("Reset")
                    flat: true
                    onClicked: win.reset()
                }

                Btn {
                    text: root.engine.tr("Cancel")
                    flat: true
                    onClicked: root.engine.adjusting = false
                }

                Btn {
                    text: root.engine.tr("Done")
                    main: true
                    onClicked: root.save()
                }
            }
        }
    }

    onSave: Qt.callLater(() => root.engine.adjusting = false) // after every screen has kept its own
}
