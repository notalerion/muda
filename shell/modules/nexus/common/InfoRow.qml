pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.pieces
import qs.components
import qs.components.controls
import qs.modules.nexus.common

KitRow {
    id: root

    property alias label: words.text
    property string subtext
    property alias value: value.text
    property var actions: [] // [{ text, bad, off, run }]
    property string icon
    property color iconColour: Colours.palette.onSurfaceVariant
    property Component leadingComponent: icon ? iconComp : null

    readonly property bool hasCustomLeading: root.leadingComponent !== null && root.leadingComponent !== iconComp

    kitName: "InfoRow"
    plainHeight: rowLayout.implicitHeight + rowLayout.anchors.margins * 2

    Component {
        id: iconComp

        MaterialIcon {
            text: root.icon
            color: root.iconColour
            fontStyle: Tokens.font.icon.small
        }
    }

    RowLayout {
        id: rowLayout

        visible: !root.useKit
        anchors.fill: parent
        anchors.margins: Tokens.padding.medium
        anchors.leftMargin: Tokens.padding.largeIncreased
        anchors.rightMargin: Tokens.padding.largeIncreased
        spacing: Tokens.spacing.medium

        Loader {
            visible: root.leadingComponent
            active: root.leadingComponent
            sourceComponent: root.leadingComponent
        }

        RowWords {
            id: words

            subtext: root.subtext
        }

        StyledText {
            id: value

            Layout.maximumWidth: root.width / 2
            horizontalAlignment: Text.AlignRight
            color: Colours.palette.onSurfaceVariant
            font: Tokens.font.body.small
            elide: Text.ElideRight
        }

        Repeater {
            model: KeyedRows {
                objectProp: "text"
                rows: root.useKit ? [] : root.actions
            }

            TextButton {
                required property var modelData

                type: TextButton.Tonal
                text: modelData.text
                disabled: Boolean(modelData.off)
                onClicked: modelData.run()
            }
        }
    }
}
