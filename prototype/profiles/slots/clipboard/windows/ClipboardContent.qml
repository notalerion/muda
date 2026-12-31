// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import "../../../styles/windows"

// The clipboard page of the Windows panel, see README.md
PanelView {
    id: root

    required property var services
    required property bool open

    readonly property var past: root.services.clipboard
    // Which card shows its Delete button
    property string opened: ""
    // Beside the button that opened it, else in the middle
    property var place: null
    readonly property int away: 12

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    motion: way
    onOpening: {
        root.place = root.past.takePlace();
        choice.start();
    }
    Keys.onPressed: event => choice.press(event)

    ClipboardChoice {
        id: choice

        past: root.past
        open: root.open
        list: list
        onDone: root.closeRequested()
    }

    PanelMotion {
        id: way

        enterTime: Motion.menuIn
        exitTime: Motion.menuOut
        solid: true
    }

    WPane {
        id: pane

        x: Math.max(root.away, Math.min(root.width - width - root.away, (root.place?.x ?? root.width / 2) - width / 2))
        y: root.height - root.away - height + (1 - way.progress) * (height + root.away * 2)
        opacity: way.fade

        contentItem: Item {
            implicitWidth: 358
            implicitHeight: 430

            Rectangle {
                anchors.fill: parent
                color: Looks.colors.bgPanelBody
            }

            WText {
                x: 16
                y: 14
                height: 28
                text: root.tr("Clipboard")
                font.pixelSize: Looks.font.pixelSize.large
                font.weight: Looks.font.weight.strong
            }

            WBorderlessButton {
                id: clearAll

                anchors.right: closeButton.left
                anchors.rightMargin: 4
                y: 12
                implicitHeight: 32
                implicitWidth: clearText.implicitWidth + 24
                visible: choice.clearable
                onClicked: root.past.clear()

                contentItem: WText {
                    id: clearText

                    horizontalAlignment: Text.AlignHCenter
                    text: root.tr("Clear all")
                }
            }

            WPanelIconButton {
                id: closeButton

                anchors.right: parent.right
                anchors.rightMargin: 8
                y: 12
                implicitWidth: 32
                implicitHeight: 32
                iconName: "dismiss"
                iconSize: 12
                genuine: true
                onClicked: root.closeRequested()
            }

            WListView {
                id: list

                anchors {
                    fill: parent
                    topMargin: 52
                    leftMargin: 12
                    rightMargin: 12
                    bottomMargin: 1
                }
                bottomMargin: 12
                spacing: 6
                clip: true
                visible: choice.lacking === ""
                model: choice.model

                delegate: ClipboardCard {
                    id: card

                    required property var modelData
                    required property int index

                    width: ListView.view.width
                    entry: card.modelData
                    current: choice.at === card.index
                    opened: root.opened === card.modelData.key
                    tr: root.tr
                    onChosen: choice.paste(card.modelData)
                    onMore: root.opened = card.opened ? "" : card.modelData.key
                    onPinned: choice.pin(card.modelData)
                    onRemoved: choice.remove(card.modelData)
                }
            }

            Column {
                anchors.centerIn: parent
                width: parent.width - 64
                spacing: 8
                visible: !["", "reading"].includes(choice.lacking)

                WText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: choice.lacking === "empty" ? root.tr("Nothing here") : root.tr("Can't show your clipboard history")
                    visible: choice.lacking !== "programs"
                    font.pixelSize: Looks.font.pixelSize.large
                    font.weight: Looks.font.weight.strong
                }
                WText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    color: Looks.colors.subfg
                    text: choice.lacking === "programs" ? root.tr("The programs cliphist and wl-clipboard are missing") : choice.lacking === "off" ? root.tr("Clipboard history is turned off.") : choice.lacking === "failed" ? root.past.error : root.tr("You'll see your clipboard history here once you've copied something.")
                }
                WButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: choice.lacking === "off"
                    checked: true
                    text: root.tr("Turn on")
                    onClicked: root.past.setEnabled(true)
                }
            }
        }
    }
}
