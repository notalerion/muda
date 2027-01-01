pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.components

KitRow {
    id: root

    property alias icon: iconLabel.text
    property alias text: words.text
    property alias subtext: words.subtext
    property string picture // of an app; a style may show it
    property string trailingIcon
    property bool plainEnd
    property alias disabled: stateLayer.disabled

    readonly property alias iconLabel: iconLabel
    readonly property alias label: words.label
    readonly property alias subLabel: words.subLabel

    signal clicked(event: MouseEvent)

    kitName: "RowButton"
    plainHeight: row.implicitHeight + Tokens.padding.medium * 2

    StateLayer {
        id: stateLayer

        visible: !root.useKit
        onClicked: e => root.clicked(e)
    }

    RowLayout {
        id: row

        visible: !root.useKit
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.margins: Tokens.padding.largeIncreased

        spacing: Tokens.spacing.medium
        opacity: root.disabled ? 0.5 : 1

        Behavior on opacity {
            Anim {}
        }

        MaterialIcon {
            id: iconLabel

            color: Colours.palette.onSurfaceVariant
            fontStyle: Tokens.font.icon.medium
            fill: 1
        }

        RowWords {
            id: words
        }

        Loader {
            asynchronous: true
            active: root.trailingIcon
            visible: active

            sourceComponent: MaterialIcon {
                text: root.trailingIcon
                color: Colours.palette.onSurfaceVariant
                fontStyle: Tokens.font.icon.medium
            }
        }
    }
}
