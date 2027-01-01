import QtQuick
import QtQuick.Layouts
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.annotation
import qs.components.controls

RowLayout {
    id: root

    required property RegionState rState

    spacing: Tokens.spacing.medium

    MaterialIcon {
        Layout.alignment: Qt.AlignVCenter
        Layout.leftMargin: Tokens.padding.medium
        text: "screenshot_region"
        color: Colours.palette.onSecondaryContainer
        fontStyle: Tokens.font.icon.medium
    }

    StyledText {
        Layout.alignment: Qt.AlignVCenter
        text: root.rState.readText ? Tr.tr("Drag to copy the text") : root.rState.scrolls ? Tr.tr("Drag over the part you will scroll") : Tr.tr("Drag to select a region")
        color: Colours.palette.onSecondaryContainer
        font: Tokens.font.body.medium
    }

    ButtonRow {
        spacing: Tokens.spacing.extraSmall

        ToolbarButton {
            isToggle: true
            checked: root.rState.showCrosshair
            icon: "my_location"
            onClicked: root.rState.showCrosshair = !root.rState.showCrosshair
        }

        ToolbarButton {
            isToggle: true
            checked: root.rState.selectClients
            icon: "select_window_2"
            onClicked: root.rState.selectClients = !root.rState.selectClients
        }

        ToolbarButton {
            visible: root.rState.canReadText
            isToggle: true
            checked: root.rState.readText
            icon: "document_scanner"
            onClicked: {
                root.rState.readText = !root.rState.readText;
                root.rState.scrolls = false;
            }
        }

        ToolbarButton {
            visible: root.rState.canScroll
            isToggle: true
            checked: root.rState.scrolls
            icon: "swipe_vertical"
            hint: Tr.tr("Long picture")
            onClicked: {
                root.rState.scrolls = !root.rState.scrolls;
                root.rState.readText = false;
            }
        }

        Repeater {
            model: root.rState.secondsToWait

            TextButton {
                required property int modelData

                type: TextButton.Tonal
                text: Tr.tr("%1 s").arg(modelData)
                description: Tr.tr("Take the picture in %1 seconds").arg(modelData)
                onClicked: root.rState.waitAsked(modelData)
            }
        }

        ToolbarButton {
            icon: "close"
            onClicked: root.rState.cancelled()
        }
    }
}
