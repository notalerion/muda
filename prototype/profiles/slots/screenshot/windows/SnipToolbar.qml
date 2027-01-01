// SPDX-License-Identifier: GPL-3.0-only
// From: upstream/end4, modules/waffle/screenSnip/WRegionSelectionPanel.qml, its bar (GPL-3.0)
// The bar of the Snipping Tool: 48 px high, buttons of 32, signs of 16. It holds what is chosen; the panel reads it
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../../styles/windows"

Item {
    id: root

    required property var services
    required property bool canStart

    property bool video: false
    property bool letters: false
    property bool markup: false
    property string mode: "rectangle"

    readonly property var capture: root.services.capture
    readonly property var modes: [
        { id: "rectangle", text: root.tr("Rectangle") },
        { id: "window", text: root.tr("Window") },
        { id: "full-screen", text: root.tr("Full screen") },
        { id: "freeform", text: root.tr("Freeform"), stillOnly: true },
        { id: "long", text: root.tr("Long picture"), stillOnly: true }
    ]

    signal started
    signal colourAsked
    signal waitAsked(seconds: int)
    signal closed
    signal menuClosed

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    function setVideo(on: bool): void {
        root.video = on;
        if (!on)
            return;
        root.letters = false;
        if (root.modes.find(m => m.id === root.mode).stillOnly)
            root.mode = "rectangle";
    }

    function setLetters(on: bool): void {
        root.video = false;
        root.mode = "rectangle";
        root.letters = on;
    }

    implicitWidth: plate.implicitWidth
    implicitHeight: plate.implicitHeight

    // Comes down from the edge
    transform: Translate {
        id: shift
    }

    Move {
        target: shift
        property: "y"
        running: root.visible
        from: -72
        to: 0
        ms: 250
        curve: Motion.settle
    }

    WRectangularShadow {
        target: plate
    }

    Rectangle {
        id: plate

        anchors.fill: parent
        implicitHeight: 48
        implicitWidth: row.implicitWidth + 16
        radius: Looks.radius.large
        color: Looks.colors.bg0Base
        border.width: 1
        border.color: Looks.colors.bg2Border

        RowLayout {
            id: row

            anchors.fill: parent
            anchors.margins: 8
            spacing: 4

            Rectangle {
                implicitWidth: 72
                implicitHeight: 32
                radius: Looks.radius.medium
                color: Looks.colors.bgPanelFooter
                border.width: 1
                border.color: ColorUtils.transparentize(Looks.colors.bg0Border, 0.7)

                Rectangle {
                    x: root.video ? 36 : 0
                    width: 36
                    height: 32
                    radius: Looks.radius.medium
                    color: Looks.colors.bg2Base
                    border.width: 1
                    border.color: Looks.colors.bg0Border

                    Behavior on x {
                        Move {
                            ms: 160
                        }
                    }

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 1
                        width: 14
                        height: 3
                        radius: 1.5
                        color: Looks.colors.accent
                    }
                }

                Row {
                    Repeater {
                        model: [
                            { video: false, icon: "camera", tip: root.tr("Snip") },
                            { video: true, icon: "video", tip: root.tr("Record") }
                        ]

                        AbstractButton {
                            id: tab

                            required property var modelData

                            width: 36
                            height: 32
                            hoverEnabled: true
                            onClicked: root.setVideo(tab.modelData.video)

                            background: Rectangle {
                                radius: Looks.radius.medium
                                color: tab.modelData.video === root.video ? "transparent" : tab.down ? Looks.colors.bg2Active : tab.hovered ? Looks.colors.bg2Hover : "transparent"
                            }
                            contentItem: Item {
                                FluentIcon {
                                    anchors.centerIn: parent
                                    icon: tab.modelData.icon
                                    genuine: true
                                    implicitSize: 16
                                    color: Looks.colors.fg
                                }
                            }

                            WToolTip {
                                extraVisibleCondition: tab.hovered
                                text: tab.modelData.tip
                            }
                        }
                    }
                }
            }

            WToolbarButton {
                id: shape

                implicitWidth: shapeSigns.implicitWidth + 20
                leftPadding: 10
                rightPadding: 10
                enabled: !root.letters
                onClicked: menu.visible = !menu.visible

                contentItem: Row {
                    id: shapeSigns

                    spacing: 6

                    FluentIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        genuine: true
                        icon: `snip-${root.mode}`
                        color: Looks.colors.fg
                        implicitSize: 16
                    }
                    FluentIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        genuine: true
                        icon: "chevron-down"
                        color: Looks.colors.fg
                        implicitSize: 10
                    }
                }

                WMenu {
                    id: menu

                    downDirection: true
                    x: -menu.margins
                    y: shape.height + 4
                    color: Looks.colors.bg1Base
                    onClosed: root.menuClosed()

                    Instantiator {
                        model: root.modes
                        onObjectAdded: (index, item) => menu.insertItem(index, item)
                        onObjectRemoved: (index, item) => menu.removeItem(item)

                        delegate: WMenuItem {
                            required property var modelData

                            genuineIcon: true
                            enabled: !(root.video && modelData.stillOnly)
                            icon.name: `snip-${modelData.id}`
                            text: modelData.text
                            checked: root.mode === modelData.id
                            onTriggered: root.mode = modelData.id
                        }
                    }
                }

                WToolTip {
                    extraVisibleCondition: shape.hovered && !menu.visible
                    text: root.tr("Snipping mode")
                }
            }

            WToolbarButton {
                id: later

                visible: !root.video
                implicitWidth: laterSigns.implicitWidth + 20
                leftPadding: 10
                rightPadding: 10
                onClicked: seconds.visible = !seconds.visible

                contentItem: Row {
                    id: laterSigns

                    spacing: 6

                    FluentIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "timer"
                        color: Looks.colors.fg
                        implicitSize: 16
                    }
                    FluentIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        genuine: true
                        icon: "chevron-down"
                        color: Looks.colors.fg
                        implicitSize: 10
                    }
                }

                WMenu {
                    id: seconds

                    downDirection: true
                    x: -seconds.margins
                    y: later.height + 4
                    color: Looks.colors.bg1Base
                    onClosed: root.menuClosed()

                    Instantiator {
                        model: root.capture.secondsToWait
                        onObjectAdded: (index, item) => seconds.insertItem(index, item)
                        onObjectRemoved: (index, item) => seconds.removeItem(item)

                        delegate: WMenuItem {
                            required property int modelData

                            icon.name: "timer"
                            text: root.tr("Snip in %1 seconds").arg(modelData)
                            onTriggered: root.waitAsked(modelData)
                        }
                    }
                }

                WToolTip {
                    extraVisibleCondition: later.hovered && !seconds.visible
                    text: root.tr("Delay snip")
                }
            }

            WToolbarIconButton {
                visible: !root.video
                icon.name: "image-edit"
                checked: root.markup
                tip: root.tr("Quick markup (Ctrl+E)")
                onClicked: root.markup = !root.markup
            }

            WToolbarButton {
                id: start

                visible: root.video
                enabled: root.canStart
                implicitWidth: startWords.implicitWidth + 24
                onClicked: root.started()

                contentItem: Item {
                    Row {
                        id: startWords

                        anchors.centerIn: parent
                        spacing: 8

                        FluentIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            icon: "record-filled"
                            genuine: true
                            implicitSize: 16
                            color: start.enabled ? Looks.colors.danger : start.fgColor
                        }
                        WText {
                            anchors.verticalCenter: parent.verticalCenter
                            font.pixelSize: Looks.text(14)
                            color: start.fgColor
                            text: root.tr("Start")
                        }
                    }
                }

                WToolTip {
                    extraVisibleCondition: start.hovered
                    text: root.capture.useObs ? root.tr("Record with OBS") : root.tr("Start recording")
                }
            }

            WToolbarIconButton {
                visible: root.video && !root.capture.useObs
                icon.name: root.capture.mic ? "mic-on" : "mic-off"
                tip: root.capture.mic ? root.tr("Mute microphone") : root.tr("Record microphone")
                onClicked: root.capture.set("mic", !root.capture.mic)
            }

            WToolbarIconButton {
                visible: root.video && !root.capture.useObs
                icon.name: root.capture.sound ? "speaker" : "speaker-mute"
                tip: root.capture.sound ? root.tr("Mute system sound") : root.tr("Record system sound")
                onClicked: root.capture.set("sound", !root.capture.sound)
            }

            WToolbarSeparator {}

            WToolbarIconButton {
                icon.name: "scan-text"
                checked: root.letters
                tip: root.tr("Text extractor")
                onClicked: root.setLetters(!root.letters)
            }

            WToolbarIconButton {
                icon.name: "eyedropper"
                tip: root.tr("Color picker")
                onClicked: root.colourAsked()
            }

            WToolbarSeparator {}

            // The cross is 12 px wide in Windows, with or without its font
            WToolbarIconButton {
                icon.name: "dismiss"
                genuine: false
                size: 19
                tip: root.tr("Close (Esc)")
                onClicked: root.closed()
            }
        }
    }
}
