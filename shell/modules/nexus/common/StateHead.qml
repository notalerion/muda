// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the heads of UpdatesPage.qml and of UpdatePage.qml of the style nothing
// How it stands, large, with what one can do. mark: the same in one word or number. level: -1 without a bar
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.components.controls

ConnectedRect {
    id: root

    property string icon
    property string mark
    property string text
    property string subtext
    property real level: -1
    property bool bad: false
    property var actions: [] // [{ text, main, off, run }]
    readonly property bool useKit: kitLoader.used

    first: true
    last: true
    useKitChrome: root.useKit
    Layout.fillWidth: true
    implicitHeight: root.useKit ? kitLoader.implicitHeight : plain.implicitHeight + Tokens.padding.largeIncreased * 2

    KitLoader {
        id: kitLoader

        row: root
        name: "StateHead"
    }

    ColumnLayout {
        id: plain

        visible: !root.useKit
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Tokens.padding.largeIncreased
        spacing: Tokens.spacing.medium

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.large

            MaterialIcon {
                text: root.icon
                color: root.bad ? Colours.palette.error : Colours.palette.primary
                fontStyle: Tokens.font.icon.extraLarge
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    text: root.text
                    font: Tokens.font.title.large
                    wrapMode: Text.WordWrap
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: root.subtext
                    color: Colours.palette.onSurfaceVariant
                    wrapMode: Text.WordWrap
                    textFormat: Text.PlainText
                }
            }
        }

        StyledProgressBar {
            Layout.fillWidth: true
            visible: root.level >= 0
            value: Math.max(0, root.level)
        }

        Flow {
            Layout.fillWidth: true
            visible: root.actions.length > 0
            spacing: Tokens.spacing.small

            Repeater {
                model: root.useKit ? [] : root.actions

                TextButton {
                    required property var modelData

                    type: modelData.main ? TextButton.Filled : TextButton.Tonal
                    text: modelData.text
                    disabled: Boolean(modelData.off)
                    onClicked: modelData.run()
                }
            }
        }
    }
}
