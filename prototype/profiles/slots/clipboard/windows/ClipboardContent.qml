// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import "../../../styles/windows"

// The clipboard page of the Windows panel, see README.md
WBarAttachedPanelContent {
    id: root

    required property var services

    readonly property var past: root.services.clipboard
    readonly property bool usable: root.past.available && root.past.enabled
    // Which card shows its Delete button
    property string opened: ""

    signal dismissed

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    function paste(key: string): void {
        root.dismissed();
        root.past.paste(key);
    }

    // The dismissal comes from the surface, which closes the slot too
    Keys.onEscapePressed: root.dismissed()

    Component.onCompleted: {
        root.past.refresh();
        list.forceActiveFocus();
    }

    contentItem: WPane {
        anchors.bottom: parent?.bottom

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
                visible: root.usable && root.past.items.some(i => !i.pinned)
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
                onClicked: root.dismissed()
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
                focus: true
                visible: root.usable && list.count > 0
                model: root.past.items
                keyNavigationEnabled: true

                Keys.onReturnPressed: root.paste(root.past.items[list.currentIndex].key)
                Keys.onEnterPressed: root.paste(root.past.items[list.currentIndex].key)
                Keys.onDeletePressed: root.past.remove(root.past.items[list.currentIndex].key)

                delegate: ClipboardCard {
                    id: card

                    required property var modelData
                    required property int index

                    width: ListView.view.width
                    entry: card.modelData
                    current: card.ListView.isCurrentItem
                    opened: root.opened === card.modelData.key
                    tr: root.tr
                    onChosen: root.paste(card.modelData.key)
                    onMore: root.opened = card.opened ? "" : card.modelData.key
                    onPinned: root.past.setPinned(card.modelData.key, !card.modelData.pinned)
                    onRemoved: root.past.remove(card.modelData.key)
                }
            }

            Column {
                anchors.centerIn: parent
                width: parent.width - 64
                spacing: 8
                visible: !list.visible

                WText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: !root.past.enabled ? root.tr("Can't show your clipboard history") : root.tr("Nothing here")
                    visible: root.past.available
                    font.pixelSize: Looks.font.pixelSize.large
                    font.weight: Looks.font.weight.strong
                }
                WText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    color: Looks.colors.subfg
                    text: !root.past.available ? root.tr("The programs cliphist and wl-clipboard are missing") : !root.past.enabled ? root.tr("Clipboard history is turned off.") : root.tr("You'll see your clipboard history here once you've copied something.")
                }
                WButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: root.past.available && !root.past.enabled
                    checked: true
                    text: root.tr("Turn on")
                    onClicked: root.past.setEnabled(true)
                }
            }
        }
    }
}
