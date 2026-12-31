// From: prototype/profiles/new-part.sh launcher minimal, then filled in
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    property bool open: false
    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0
    readonly property string screenName: root.screen ? root.screen.name : ""

    function close(): void {
        root.bus.close("launcher", root.screenName);
    }

    function start(program: var): void {
        if (!program)
            return;
        root.close();
        root.services.apps.launch(program.id);
    }

    visible: root.committed && root.open
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }

    WlrLayershell.namespace: "muda-proto-launcher-minimal"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onVisibleChanged: {
        search.text = "";
        if (root.visible)
            search.forceActiveFocus();
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot === "launcher" && (screenName === "" || screenName === root.screenName))
                root.open = isOpen;
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.close()
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(root.tokens.width ?? 520, root.width - 32)
        height: Math.min(480, root.height - 96)
        radius: root.tokens.radius ?? 16
        color: root.tokens.surface
        border { width: 1; color: root.tokens.border }

        MouseArea {
            anchors.fill: parent
        }

        TextInput {
            id: search

            anchors { top: parent.top; left: parent.left; right: parent.right; margins: 20 }
            color: root.tokens.fg
            selectionColor: root.tokens.accent
            selectedTextColor: root.tokens.bg
            font.family: root.tokens.fontFamily
            font.pixelSize: 20
            clip: true

            onTextChanged: list.currentIndex = 0
            Keys.onEscapePressed: root.close()
            Keys.onUpPressed: list.decrementCurrentIndex()
            Keys.onDownPressed: list.incrementCurrentIndex()
            Keys.onReturnPressed: root.start(list.model[list.currentIndex])
            Keys.onEnterPressed: root.start(list.model[list.currentIndex])

            Text {
                visible: search.text === ""
                text: root.services.i18n.tr("Search")
                color: root.tokens.muted
                font: search.font
            }
        }

        ListView {
            id: list

            anchors { top: search.bottom; bottom: parent.bottom; left: parent.left; right: parent.right; margins: 12 }
            clip: true
            model: root.visible ? root.services.apps.search(search.text) : []

            delegate: Rectangle {
                id: row

                required property var modelData
                required property int index

                width: list.width
                height: 44
                radius: 10
                color: ListView.isCurrentItem ? root.tokens.raised : "transparent"

                Image {
                    id: icon

                    anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                    width: 28
                    height: 28
                    sourceSize { width: 56; height: 56 }
                    source: row.modelData.iconPath
                }

                Text {
                    anchors { left: icon.right; right: parent.right; margins: 12; verticalCenter: parent.verticalCenter }
                    text: row.modelData.name
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: root.tokens.fg
                    font.family: root.tokens.fontFamily
                    font.pixelSize: 15
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onPositionChanged: list.currentIndex = row.index
                    onClicked: root.start(row.modelData)
                }
            }

            Text {
                anchors.centerIn: parent
                visible: list.count === 0
                text: root.services.i18n.tr("Nothing found")
                color: root.tokens.muted
                font.family: root.tokens.fontFamily
                font.pixelSize: 15
            }
        }
    }
}
