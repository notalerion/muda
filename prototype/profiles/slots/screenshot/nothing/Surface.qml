// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/shot/Shot.qml, its windows (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.pieces
import "../../../styles/nothing/glyph"

ScreenPanel {
    id: root

    property string shot: ""
    property rect shotArea

    function drop(): void {
        root.shot = "";
    }

    function draw(file: string): void {
        root.drop();
        root.services.capture.markUp(file, root.screen.name);
    }

    function hold(on: bool): void {
        root.services.capture.cardHolders += on ? 1 : -1;
    }

    slot: "screenshot"
    style: "nothing"
    everywhere: true
    lingers: true

    onOpened: root.drop()
    onUsableChanged: {
        root.hold(root.usable);
        root.drop();
    }
    Component.onDestruction: {
        if (root.usable)
            root.hold(false);
    }

    Skin {
        part: root
    }

    Connections {
        target: root.services?.capture ?? null

        function onTaken(file: string, area: rect, edit: bool): void {
            const x = area.x + area.width / 2 - root.screen.x;
            const y = area.y + area.height / 2 - root.screen.y;
            if (!root.usable || x < 0 || y < 0 || x >= root.screen.width || y >= root.screen.height)
                return;
            root.shot = "";
            root.shotArea = Qt.rect(area.x - root.screen.x, area.y - root.screen.y, area.width, area.height);
            if (edit)
                root.draw(file);
            else
                root.shot = file;
        }
    }

    content: Item {
        id: stage

        property real shown: 0

        Component.onCompleted: stage.shown = Qt.binding(() => root.open ? 1 : 0)
        onShownChanged: {
            if (stage.shown === 0)
                root.gone();
        }

        Behavior on shown {
            Glide {}
        }

        Aim {
            screen: root.screen
            services: root.services
            t: stage.shown
            onCancelled: root.close()
            onFired: action => {
                const capture = root.services.capture;
                root.closeAndRun(0, () => action(capture));
            }
        }
    }

    CaptureCount {
        screen: root.committed ? root.screen : null
        capture: root.services.capture
        style: root.style

        content: Rectangle {
            implicitWidth: 72
            implicitHeight: 72
            radius: 36
            color: Theme.bg
            border { width: 1; color: Theme.s3 }

            Num {
                anchors.centerIn: parent
                text: String(root.services.capture.waiting)
                font.pixelSize: 40
            }
        }
    }

    LazyLoader {
        active: root.shot !== ""

        component: Fired {
            screen: root.screen
            services: root.services
            shot: root.shot
            area: root.shotArea
            surfaceNamespace: root.surfaceNamespace
            onEdit: root.draw(root.shot)
            onDone: root.shot = ""
        }
    }
}
