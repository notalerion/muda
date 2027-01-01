import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components.controls

KitRow {
    id: root

    property alias label: words.text
    property string icon // a style may show it
    property string subtext
    property alias menuItems: splitButton.menuItems
    property alias active: splitButton.active
    property alias fallbackText: splitButton.fallbackText
    property alias fallbackIcon: splitButton.fallbackIcon
    property alias menuOnTop: splitButton.menuOnTop

    signal selected(item: MenuItem)

    kitName: "SelectRow"
    plainHeight: rowLayout.implicitHeight + rowLayout.anchors.margins * 2
    clip: false
    z: (root.useKit && root.kitItem?.expanded) ? 10 : (splitButton.expanded ? 1 : 0)

    RowLayout {
        id: rowLayout

        visible: !root.useKit
        anchors.fill: parent
        anchors.margins: Tokens.padding.medium
        anchors.leftMargin: Tokens.padding.largeIncreased
        anchors.rightMargin: Tokens.padding.largeIncreased
        spacing: Tokens.spacing.medium

        RowWords {
            id: words

            subtext: root.subtext
        }

        SplitButton {
            id: splitButton

            type: SplitButton.Tonal
            stateLayer.tab: false // Does the same as the arrow beside it
            stateLayer.onClicked: splitButton.expanded = !splitButton.expanded
            menu.onItemSelected: item => root.selected(item)
        }
    }
}
