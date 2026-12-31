// SPDX-License-Identifier: GPL-3.0-or-later
// Windows 11 desktop icon tile: strict Win11 100% scale icon sizes (32 / 48 / 96 px),
// 4 px selection plate, 12/16 white shadowed caption, drag detection, and inline WinUI 3 rename.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../styles/windows"

Item {
    id: root

    required property var entry
    property var services: null
    property var skin: null // { font, capitals, radius, ink, picture } of another style; with ink the words have no shadow, picture is an effect for the icon
    required property int iconPx
    required property int tileWidth
    required property int tileHeight
    required property bool selected
    required property bool focused
    required property bool renaming
    required property bool dropHighlight
    required property bool dragging

    property bool hovered: tileMouse.containsMouse
    property bool pressed: tileMouse.pressed && tileMouse.pressedButtons === Qt.LeftButton
    property bool _dragActive: false
    property bool _suppressNextClick: false
    property real _pressLocalX: 0
    property real _pressLocalY: 0

    signal clickedTile(int modifiers)
    signal activatedTile()
    signal contextMenuRequested(real canvasX, real canvasY)
    signal dragStarted(real canvasX, real canvasY)
    // Let go. The way in between belongs to the drag and drop of the compositor (Surface.qml)
    signal dragEnded()
    signal commitRename(string newName)
    signal cancelRename()

    readonly property string entryId: String(root.entry?.id ?? "")
    readonly property string displayName: String(root.entry?.displayName ?? root.entry?.name ?? "")
    readonly property string rawName: String(root.entry?.name ?? root.displayName)
    readonly property bool isDir: Boolean(root.entry?.isDir)
    readonly property bool isShortcut: Boolean(root.entry?.isShortcut)
    readonly property string iconName: String(root.entry?.iconName ?? "text-x-generic")
    readonly property string fallbackGlyph: String(root.entry?.fallbackGlyph ?? (root.isDir ? "folder" : "news"))
    readonly property string resolvedIconUrl: {
        if (root.iconName === "")
            return "";
        const appsSvc = root.services?.apps ?? Looks.services?.apps;
        if (appsSvc && typeof appsSvc.iconNamed === "function") {
            const resolved = String(appsSvc.iconNamed(root.iconName) ?? "");
            if (resolved !== "")
                return resolved;
        }
        return Quickshell.iconPath(root.iconName, true);
    }

    width: root.tileWidth
    height: root.tileHeight
    opacity: root.dragging ? 0.42 : 1.0

    // Windows 11 selection / hover plate (4 px radius, translucent light tint over wallpaper)
    Rectangle {
        id: plate

        anchors.fill: parent
        radius: root.skin?.radius ?? 4
        color: {
            if (root.dropHighlight)
                return ColorUtils.applyAlpha(Looks.colors.accent, 0.34);
            if (root.selected && root.hovered)
                return Qt.rgba(1, 1, 1, 0.28);
            if (root.selected)
                return Qt.rgba(1, 1, 1, 0.20);
            if (root.pressed)
                return Qt.rgba(1, 1, 1, 0.12);
            if (root.hovered)
                return Qt.rgba(1, 1, 1, 0.14);
            return "transparent";
        }
        border {
            width: 1
            color: {
                if (root.dropHighlight)
                    return Looks.colors.accent;
                if (root.selected && root.hovered)
                    return Qt.rgba(1, 1, 1, 0.68);
                if (root.selected)
                    return root.focused ? Qt.rgba(1, 1, 1, 0.56) : Qt.rgba(1, 1, 1, 0.38);
                if (root.hovered)
                    return Qt.rgba(1, 1, 1, 0.32);
                return "transparent";
            }
        }
    }

    // Icon graphic box (32 / 48 / 96 px centered horizontally)
    Item {
        id: iconBox

        width: root.iconPx
        height: root.iconPx
        anchors {
            top: parent.top
            topMargin: root.iconPx >= 96 ? 8 : 6
            horizontalCenter: parent.horizontalCenter
        }

        Image {
            id: themedIcon

            anchors.fill: parent
            source: root.resolvedIconUrl
            fillMode: Image.PreserveAspectFit
            smooth: true
            asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
            sourceSize: {
                // qmllint disable missing-property
                const dpr = root.QsWindow.window?.devicePixelRatio ?? 1;
                // qmllint enable missing-property
                const px = Math.max(16, Math.round(root.iconPx * dpr));
                return Qt.size(px, px);
            }
            visible: status === Image.Ready
            layer.enabled: Boolean(root.skin?.picture)
            layer.effect: root.skin?.picture ?? null
        }

        FluentIcon {
            anchors.centerIn: parent
            visible: themedIcon.status !== Image.Ready
            icon: root.fallbackGlyph
            implicitSize: root.iconPx
            color: Looks.colors.fg
        }

        // Windows 11 shortcut badge (bottom-left white square + blue arrow)
        Rectangle {
            visible: root.isShortcut
            anchors {
                left: parent.left
                bottom: parent.bottom
            }
            width: Math.max(12, Math.round(root.iconPx * 0.28))
            height: width
            radius: 2
            color: root.skin?.plate ?? "#F3F3F3"
            border {
                width: 1
                color: root.skin?.line ?? "#80000000"
            }

            FluentIcon {
                anchors.centerIn: parent
                icon: "arrow-up-left"
                rotation: 90 // the arrow of Windows points up and to the right
                implicitSize: Math.max(8, parent.width - 4)
                color: root.skin?.arrow ?? "#0067C0"
            }
        }
    }

    // Windows 11 12/16 white caption with 1 px drop shadow (readable over light & dark wallpapers)
    Item {
        id: labelArea

        visible: !root.renaming
        anchors {
            top: iconBox.bottom
            topMargin: 4
            left: parent.left
            right: parent.right
            leftMargin: 3
            rightMargin: 3
            bottom: parent.bottom
            bottomMargin: 2
        }

        Text {
            x: 0
            y: 1
            width: parent.width
            height: parent.height
            text: root.displayName
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignTop
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            maximumLineCount: root.selected ? 3 : 2
            elide: Text.ElideRight
            font {
                family: root.skin?.font ?? Looks.font.family.ui
                capitalization: root.skin?.capitals ? Font.AllUppercase : Font.MixedCase
                pixelSize: root.skin?.capitals ? 11 : 12
                weight: Font.Normal
            }
            lineHeight: 16
            lineHeightMode: Text.FixedHeight
            color: root.skin?.ink ? "transparent" : "#CC000000"
        }

        Text {
            anchors.fill: parent
            text: root.displayName
            textFormat: Text.PlainText
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignTop
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            maximumLineCount: root.selected ? 3 : 2
            elide: Text.ElideRight
            font {
                family: root.skin?.font ?? Looks.font.family.ui
                capitalization: root.skin?.capitals ? Font.AllUppercase : Font.MixedCase
                pixelSize: root.skin?.capitals ? 11 : 12
                weight: Font.Normal
            }
            lineHeight: 16
            lineHeightMode: Text.FixedHeight
            color: root.skin?.ink ?? "#FFFFFF"
        }
    }

    // Inline rename is hosted on WlrLayer.Overlay (Surface.qml) so it always receives Exclusive keyboard focus.
    // Hide the static label underneath while renaming so the overlay TextInput sits cleanly in its place.

    MouseArea {
        id: tileMouse

        anchors.fill: parent
        enabled: !root.renaming
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        onPressed: mouse => {
            if (mouse.button === Qt.RightButton) {
                const pt = root.mapToItem(root.parent, mouse.x, mouse.y);
                root.contextMenuRequested(pt.x, pt.y);
                mouse.accepted = true;
                return;
            }
            if (mouse.button === Qt.LeftButton) {
                root._dragActive = false;
                root._suppressNextClick = false;
                root._pressLocalX = mouse.x;
                root._pressLocalY = mouse.y;
                mouse.accepted = true;
            }
        }

        onPositionChanged: mouse => {
            if (!(mouse.buttons & Qt.LeftButton))
                return;
            const dx = mouse.x - root._pressLocalX;
            const dy = mouse.y - root._pressLocalY;
            const pt = root.mapToItem(root.parent, mouse.x, mouse.y);
            if (!root._dragActive && (dx * dx + dy * dy) >= 36) {
                root._dragActive = true;
                root.dragStarted(pt.x, pt.y);
            }
        }

        onCanceled: {
            root._dragActive = false;
            root.dragEnded();
        }

        onReleased: mouse => {
            if (mouse.button !== Qt.LeftButton)
                return;
            if (root._dragActive) {
                root._dragActive = false;
                root._suppressNextClick = true;
                root.dragEnded();
            }
        }

        onClicked: mouse => {
            if (mouse.button === Qt.LeftButton) {
                if (root._suppressNextClick) {
                    root._suppressNextClick = false;
                    return;
                }
                root.clickedTile(mouse.modifiers);
            }
        }

        onDoubleClicked: mouse => {
            if (mouse.button === Qt.LeftButton) {
                root._dragActive = false;
                root.activatedTile();
            }
        }
    }
}
