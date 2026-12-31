// SPDX-License-Identifier: GPL-3.0-or-later
// Caelestia default-style wallpaper picker:
// per-screen / portrait-aware wallpaper browser consuming services.wallpaper with zero idle wakeups.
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
    property var choice: null

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0

    readonly property string screenNameKey: root.screen ? root.screen.name : ""
    readonly property bool lightMode: (root.tokens?.mode ?? "dark") === "light"

    readonly property color bgCol: root.tokens?.bg ?? (root.lightMode ? "#f5f4f8" : "#141318")
    readonly property color surfCol: root.tokens?.surface ?? (root.lightMode ? "#ffffff" : "#1f1e25")
    readonly property color surfAltCol: root.lightMode ? "#ebe8f2" : "#292731"
    readonly property color fgCol: root.tokens?.fg ?? (root.lightMode ? "#1b1a20" : "#e6e1e9")
    readonly property color mutedCol: root.tokens?.muted ?? (root.lightMode ? "#666270" : "#96909e")
    readonly property color accentCol: root.tokens?.accent ?? "#cba6f7"
    readonly property color accentInkCol: root.lightMode ? "#ffffff" : "#1d1528"
    readonly property color borderCol: root.tokens?.border ?? (root.lightMode ? "#dad5e2" : "#34313e")

    readonly property int panelRadius: Math.max(16, Number(root.tokens?.radius ?? 24))
    readonly property int panelWidth: Math.max(320, Math.min(Number(root.tokens?.width ?? 760), Math.max(320, root.width - 36)))
    readonly property int panelHeight: Math.max(280, Math.min(Number(root.tokens?.height ?? 520), Math.max(280, root.height - 64)))
    readonly property int cols: Math.max(2, Math.min(4, Math.floor((root.panelWidth - 44) / 176)))

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    function still(path: string): string {
        return root.fileUrl(root.services?.wallpaper?.stillOf?.(path) ?? path);
    }

    function fileUrl(path: string): string {
        if (path === "")
            return "";
        return (path.startsWith("file://") || path.startsWith("image://")) ? path : `file://${path}`;
    }

    visible: root.committed && root.open
    color: "transparent"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    WlrLayershell.namespace: "muda-proto-wallpaper-default"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Component.onCompleted: {
        root.choice = root.services.wallpaper.choice.createObject(root);
        if (root.bus && typeof root.bus.isOpen === "function")
            root.open = Boolean(root.bus.isOpen("wallpaper", root.screenNameKey));
    }

    onVisibleChanged: {
        if (!root.visible) {
            root.choice?.end();
            return;
        }
        root.choice.begin(root.screenNameKey);
    }

    Connections {
        target: root.choice

        function onDone(): void {
            root.bus.close("wallpaper", root.screenNameKey);
        }
    }

    Connections {
        target: root.bus

        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            if (slot === "wallpaper" && (screenName === "" || screenName === root.screenNameKey))
                root.open = isOpen;
        }
    }

    Loader {
        anchors.fill: parent
        active: root.visible

        sourceComponent: FocusScope {
            anchors.fill: parent
            focus: root.visible

            Connections {
                target: root.choice

                function onStepped(): void {
                    wallRowsView.positionViewAtIndex(Math.floor(root.choice.index / root.cols), ListView.Contain);
                }
            }

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.45)

            MouseArea {
                anchors.fill: parent
                onClicked: root.choice.back()
            }
        }

        Rectangle {
            id: card

            anchors.centerIn: parent
            width: root.panelWidth
            height: root.panelHeight
            radius: root.panelRadius
            color: root.bgCol
            border {
                width: 1
                color: root.borderCol
            }

            MouseArea {
                anchors.fill: parent
            }

            Column {
                anchors {
                    fill: parent
                    margins: 20
                }
                spacing: 12

                // Header + Search + Random
                Row {
                    width: parent.width
                    spacing: 10

                    Rectangle {
                        width: parent.width - randomBtn.width - applyBtn.width - 20
                        height: 38
                        radius: 19
                        color: root.surfCol
                        border {
                            width: 1
                            color: searchInput.activeFocus ? root.accentCol : root.borderCol
                        }

                        TextInput {
                            id: searchInput

                            anchors {
                                fill: parent
                                leftMargin: 16
                                rightMargin: 16
                            }
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true
                            color: root.fgCol
                            selectionColor: root.accentCol
                            selectedTextColor: root.accentInkCol
                            font.pixelSize: 14
                            Component.onCompleted: {
                                if (root.visible)
                                    forceActiveFocus();
                            }
                            onTextChanged: root.choice.query = searchInput.text

                            Text {
                                visible: searchInput.text.length === 0
                                anchors.verticalCenter: parent.verticalCenter
                                textFormat: Text.PlainText
                                text: root.tr("Search wallpapers…")
                                font.pixelSize: 14
                                color: root.mutedCol
                            }

                            Keys.onPressed: event => event.accepted = root.choice.press(event.key, root.cols, searchInput.cursorPosition === 0, searchInput.cursorPosition === searchInput.text.length)
                        }
                    }

                    PillButton {
                        id: randomBtn

                        text: root.tr("Random")
                        highlighted: false
                        onClicked: root.choice.random()
                    }

                    PillButton {
                        id: applyBtn

                        text: root.tr("Apply")
                        highlighted: true
                        onClicked: root.choice.take()
                    }
                }

                // Target scope + Orientation filter row
                Row {
                    width: parent.width
                    spacing: 8

                    PillButton {
                        text: root.tr("All screens")
                        highlighted: !root.choice.onlyHere
                        compact: true
                        onClicked: root.choice.onlyHere = false
                    }

                    PillButton {
                        text: root.screenNameKey !== ""
                            ? `${root.tr("Only")} ${root.screenNameKey}${root.choice.upright ? " (" + root.tr("Portrait") + ")" : ""}`
                            : root.tr("This screen")
                        highlighted: root.choice.onlyHere
                        compact: true
                        onClicked: root.choice.onlyHere = true
                    }

                    PillButton {
                        visible: root.choice.hasOwn
                        text: root.tr("Use global")
                        highlighted: false
                        compact: true
                        onClicked: root.choice.dropOwn()
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 1
                        height: 18
                        color: root.borderCol
                    }

                    PillButton {
                        text: root.tr("Any")
                        highlighted: root.choice.shape === ""
                        compact: true
                        onClicked: root.choice.shape = ""
                    }

                    PillButton {
                        text: root.tr("Portrait")
                        highlighted: root.choice.shape === "portrait"
                        compact: true
                        onClicked: root.choice.shape = "portrait"
                    }

                    PillButton {
                        text: root.tr("Landscape")
                        highlighted: root.choice.shape === "landscape"
                        compact: true
                        onClicked: root.choice.shape = "landscape"
                    }
                }

                // Category pills when subfolders exist
                ListView {
                    visible: root.choice.groups.length > 0
                    width: parent.width
                    height: 30
                    orientation: ListView.Horizontal
                    spacing: 6
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: ["", ...root.choice.groups]

                    delegate: PillButton {
                        required property string modelData

                        text: modelData || root.tr("All")
                        highlighted: root.choice.group === modelData
                        compact: true
                        onClicked: root.choice.group = modelData
                    }
                }

                // Thumbnail grid
                ListView {
                    id: wallRowsView

                    width: parent.width
                    height: Math.max(120, parent.height - y)
                    clip: true
                    spacing: 10
                    boundsBehavior: Flickable.StopAtBounds
                    model: ScriptModel {
                        objectProp: "id"
                        values: root.choice.rows(root.cols)
                    }

                    delegate: Row {
                        id: gridRow

                        required property var modelData

                        readonly property int cellW: Math.floor((wallRowsView.width - (root.cols - 1) * 10) / root.cols)

                        width: wallRowsView.width
                        height: 126
                        spacing: 10

                        Repeater {
                            model: ScriptModel {
                                objectProp: "id"
                                values: gridRow.modelData.items
                            }

                            Rectangle {
                                id: tile

                                required property var modelData

                                readonly property int flatIdx: Number(tile.modelData.flatIdx ?? 0)
                                readonly property bool selected: root.choice.index === flatIdx
                                readonly property bool activeHere: tile.modelData.path === root.choice.live

                                width: gridRow.cellW
                                height: 126
                                radius: 14
                                color: root.surfCol
                                clip: true
                                border {
                                    width: tile.selected ? 2 : 1
                                    color: tile.selected ? root.accentCol : root.borderCol
                                }

                                Image {
                                    anchors {
                                        top: parent.top
                                        left: parent.left
                                        right: parent.right
                                        bottom: labelBar.top
                                        margins: 3
                                    }
                                    source: root.visible ? root.still(String(tile.modelData.path)) : ""
                                    sourceSize: Qt.size(gridRow.cellW, 96)
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: false
                                }

                                Rectangle {
                                    id: labelBar

                                    anchors {
                                        left: parent.left
                                        right: parent.right
                                        bottom: parent.bottom
                                    }
                                    height: 28
                                    color: tile.selected ? root.surfAltCol : root.surfCol

                                    Text {
                                        anchors {
                                            left: parent.left
                                            leftMargin: 10
                                            right: activeDot.left
                                            rightMargin: 6
                                            verticalCenter: parent.verticalCenter
                                        }
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        text: String(tile.modelData.baseName ?? "")
                                        font.pixelSize: 12
                                        color: root.fgCol
                                    }

                                    Rectangle {
                                        id: activeDot

                                        anchors {
                                            right: parent.right
                                            rightMargin: 10
                                            verticalCenter: parent.verticalCenter
                                        }
                                        width: tile.activeHere ? 8 : 0
                                        height: 8
                                        radius: 4
                                        visible: tile.activeHere
                                        color: root.accentCol
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.choice.click(tile.flatIdx)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    }

    component PillButton: Rectangle {
        id: btn

        property string text: ""
        property bool highlighted: false
        property bool compact: false

        signal clicked

        width: btnText.implicitWidth + (btn.compact ? 22 : 28)
        height: btn.compact ? 28 : 38
        radius: height / 2
        color: btn.highlighted ? root.accentCol : root.surfCol
        border {
            width: 1
            color: btn.highlighted ? root.accentCol : root.borderCol
        }

        Text {
            id: btnText

            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: btn.text
            font.pixelSize: btn.compact ? 12 : 13
            color: btn.highlighted ? root.accentInkCol : root.fgCol
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }
}
