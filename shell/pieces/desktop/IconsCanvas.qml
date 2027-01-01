// SPDX-License-Identifier: GPL-3.0-or-later
// New: taken out of DesktopIcons.qml; what is seen on the desktop and where the hand goes, what it means says `icons`
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Wayland
import qs.pieces
import "dragged.js" as Dragged

Item {
    id: root

    required property var icons
    readonly property var files: root.icons.files
    readonly property DesktopSkin skin: root.icons.skin
    readonly property var metrics: root.icons.metrics
    readonly property int keyboard: root.icons.committed ? asker.focus : WlrKeyboardFocus.None
    property bool pressBecameDrag: false

    function askWithNoButtonHeld(): void {
        asker.asking = true;
        root.focusIcons();
    }

    function focusIcons(): void {
        desk.forceActiveFocus();
    }

    function lift(drag: var): bool {
        root.pressBecameDrag = true;
        held.flying = false;
        return held.grabToImage(picture => {
            if (root.files.drag !== drag)
                return;
            const data = ({ "application/x-muda-icons": drag.ids.length.toString() });
            if (drag.paths.length > 0)
                data["text/uri-list"] = data["application/x-kde4-urilist"] = drag.paths.map(p => "file://" + p.split("/").map(encodeURIComponent).join("/")).join("\r\n");
            held.Drag.mimeData = data;
            held.Drag.imageSource = picture.url;
            held.Drag.hotSpot = Qt.point(drag.grabX, drag.grabY);
            held.Drag.supportedActions = drag.paths.length > 0 ? Qt.MoveAction | Qt.CopyAction | Qt.LinkAction : Qt.MoveAction;
            held.Drag.active = true;
        }, Qt.size(held.width, held.height));
    }

    function land(): void {
        held.Drag.active = false;
    }

    KeyboardAsk {
        id: asker

        held: desk.Window.active
    }

    FocusScope {
        id: desk

        anchors.fill: parent
        onWidthChanged: root.files.setCanvas(root.icons.screenName, width, height)
        onHeightChanged: root.files.setCanvas(root.icons.screenName, width, height)
        Keys.onPressed: event => {
            const walks = [Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down].includes(event.key);
            event.accepted = event.isAutoRepeat && !walks || root.icons.key(event.key, event.modifiers);
        }

        DropArea {
            anchors.fill: parent
            function point(drag: var): void {
                root.icons.dropId = root.icons.takerAt(drag.x, drag.y, root.icons.ownDrag(drag))?.id ?? "";
            }

            onEntered: drag => {
                if (root.icons.ownDrag(drag) || Dragged.isTaken(drag)) {
                    point(drag);
                    drag.accept(root.icons.dropAction(drag));
                } else {
                    drag.accepted = false;
                }
            }
            onPositionChanged: drag => {
                point(drag);
                drag.accept(root.icons.dropAction(drag));
            }
            onExited: root.icons.dropId = ""
            onDropped: drop => {
                root.askWithNoButtonHeld();
                root.icons.dropped(drop);
            }
        }

        MouseArea {
            id: ground

            property point from
            property bool stretched: false
            readonly property rect band: Qt.rect(Math.min(ground.from.x, ground.mouseX), Math.min(ground.from.y, ground.mouseY), Math.abs(ground.mouseX - ground.from.x), Math.abs(ground.mouseY - ground.from.y))

            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onPressed: mouse => {
                root.focusIcons();
                root.icons.use();
                root.icons.clearSelection();
                if (mouse.button === Qt.RightButton)
                    return root.icons.openMenu(null, mouse.x, mouse.y);
                root.icons.closeMenu();
                ground.from = Qt.point(mouse.x, mouse.y);
                ground.stretched = false;
            }
            onPositionChanged: mouse => {
                if (!(mouse.buttons & Qt.LeftButton))
                    return;
                ground.stretched = ground.stretched || Math.hypot(mouse.x - ground.from.x, mouse.y - ground.from.y) >= 5;
                if (ground.stretched)
                    root.icons.selectIn(ground.band);
            }
            onReleased: mouse => {
                if (mouse.button === Qt.LeftButton)
                    ground.stretched = false;
            }
            onCanceled: ground.stretched = false
        }

        Item {
            anchors.fill: parent
            visible: root.icons.shown

            Repeater {
                model: KeyedRows {
                    objectProp: "id"
                    rows: root.icons.laidOutItems
                }

                IconTile {
                    id: tile

                    required property var modelData
                    readonly property string itemId: tile.modelData.id

                    x: Math.round(tile.modelData.x)
                    y: Math.round(tile.modelData.y)
                    entry: tile.modelData.entry
                    services: root.icons.services
                    skin: root.skin
                    metrics: root.metrics
                    selected: root.icons.isSelected(tile.itemId)
                    focused: desk.activeFocus && root.icons.focusedId === tile.itemId
                    renaming: root.icons.renamingId === tile.itemId
                    dropHighlight: root.icons.dropId === tile.itemId
                    dragging: Boolean(root.files.drag?.ids.includes(tile.itemId)) || root.files.cutPaths.includes(String(tile.entry.path ?? ""))

                    onClickedTile: modifiers => root.icons.selectTile(tile.itemId, modifiers)
                    onActivatedTile: root.icons.openEntry(tile.entry)
                    onContextMenuRequested: (x, y) => root.icons.openMenu(tile.modelData, x, y)
                    onDragStarted: (x, y) => root.icons.beginDrag(tile.itemId, x, y)
                    onDragEnded: if (!held.flying) root.icons.endDrag()
                }
            }
        }

        Rectangle {
            visible: ground.stretched
            x: Math.round(ground.band.x)
            y: Math.round(ground.band.y)
            width: Math.round(ground.band.width)
            height: Math.round(ground.band.height)
            color: Qt.alpha(root.skin.mark, 0.28)
            border {
                width: 1
                color: root.skin.mark
            }
        }

        Item {
            id: held

            property bool flying: false
            readonly property var items: root.files.drag?.items ?? []

            x: -2 * width
            width: root.metrics.cellW + 16
            height: root.metrics.cellH + 16
            Drag.dragType: Drag.Automatic
            Drag.proposedAction: Qt.MoveAction
            Drag.onDragStarted: held.flying = true
            Drag.onDragFinished: root.icons.endDrag()

            Repeater {
                model: held.items.slice(0, 3)

                IconTile {
                    required property var modelData
                    required property int index

                    x: index * 6
                    y: index * 6
                    z: -index
                    entry: index === 0 ? modelData.entry : Object.assign({}, modelData.entry, { displayName: "" })
                    services: root.icons.services
                    skin: root.skin
                    metrics: root.metrics
                    opacity: 0.8 - index * 0.2
                }
            }

            Rectangle {
                visible: held.items.length > 1
                x: (root.metrics.cellW - width) / 2
                y: 6 + (root.metrics.iconPx - height) / 2
                width: Math.max(height, count.implicitWidth + 10)
                height: 22
                color: root.skin.accent
                border.width: 1
                border.color: "#FFFFFF"

                Text {
                    id: count

                    anchors.centerIn: parent
                    text: String(held.items.length)
                    font.family: root.skin.font
                    font.pixelSize: 12
                    color: root.skin.accentInk
                }
            }
        }

        Column {
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: 16
            }
            spacing: 8

            Loader {
                active: root.files.pasting && root.icons.inUse
                visible: active
                anchors.horizontalCenter: parent.horizontalCenter

                sourceComponent: Notice {
                    width: Math.max(220, implicitWidth)
                    height: 44
                    lift: 6
                    text: root.files.longTask === "compress" ? root.icons.tr("Compressing items") : root.icons.tr("Copying items to Desktop")

                    BusyLine {
                        anchors {
                            left: parent.left
                            right: parent.right
                            bottom: parent.bottom
                            leftMargin: 14
                            rightMargin: 14
                            bottomMargin: 8
                        }
                        height: 3
                        color: root.skin.accent
                    }
                }
            }

            Notice {
                visible: root.icons.noticeText !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(root.width - 32, implicitWidth)
                height: 36
                text: root.icons.noticeText

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.icons.pressNotice()
                }
            }
        }
    }

    Item {
        anchors.fill: parent

        PointHandler {
            acceptedButtons: Qt.LeftButton
            onActiveChanged: {
                if (active)
                    root.pressBecameDrag = false;
                else if (!root.pressBecameDrag)
                    root.askWithNoButtonHeld();
            }
        }
    }

    component Notice: Rectangle {
        id: notice

        property alias text: words.text
        property int lift: 0

        implicitWidth: words.implicitWidth + 36
        radius: 8
        color: root.skin.notice
        border {
            width: 1
            color: root.skin.noticeBorder
        }

        Text {
            id: words

            anchors.centerIn: parent
            anchors.verticalCenterOffset: -notice.lift
            width: Math.min(implicitWidth, notice.width - 24)
            elide: Text.ElideRight
            textFormat: Text.PlainText
            font.family: root.skin.font
            font.pixelSize: 14
            color: root.skin.fg
        }
    }
}
