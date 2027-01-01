pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls

RowLayout {
    id: root

    required property Annotation annotation
    property AnnotationLook look: AnnotationLook {}
    property bool canCrop
    property bool cropping

    signal saved
    signal copied
    signal cancelled
    signal cropWanted(on: bool)

    spacing: Tokens.spacing.medium

    ButtonRow {
        spacing: Tokens.spacing.extraSmall

        Repeater {
            model: root.annotation.tools

            ToolbarButton {
                required property var modelData

                look: root.look
                isToggle: true
                checked: !root.cropping && root.annotation.document.tool === modelData.tool
                icon: modelData.icon
                hint: `${modelData.name} (${modelData.keys.split("").join(", ")})`
                onClicked: {
                    root.annotation.document.tool = modelData.tool;
                    root.cropWanted(false);
                    checkedChanged();
                }
            }
        }

        ToolbarButton {
            visible: root.canCrop
            look: root.look
            isToggle: true
            checked: root.cropping
            icon: "crop"
            hint: `${Tr.tr("Crop")} (K)`
            onClicked: {
                root.cropWanted(!root.cropping);
                checkedChanged();
            }
        }
    }

    Separator {}

    ButtonRow {
        spacing: Tokens.spacing.extraSmall

        ToolbarButton {
            look: root.look
            disabled: !root.annotation.document.canUndo
            icon: "undo"
            hint: `${Tr.tr("Undo")} (Ctrl+Z)`
            onClicked: root.annotation.document.undo()
        }

        ToolbarButton {
            look: root.look
            disabled: !root.annotation.document.canRedo
            icon: "redo"
            hint: `${Tr.tr("Redo")} (Ctrl+Y, Ctrl+Shift+Z)`
            onClicked: root.annotation.document.redo()
        }
    }

    Separator {}

    ButtonRow {
        spacing: Tokens.spacing.extraSmall

        ToolbarButton {
            look: root.look
            icon: "close"
            hint: `${Tr.tr("Close")} (Esc)`
            onClicked: root.cancelled()
        }

        WordButton {
            look: root.look
            strong: root.look.soft
            icon: "content_copy"
            text: Tr.tr("Copy")
            onClicked: root.copied()
        }

        WordButton {
            look: root.look
            strong: true
            icon: "check"
            text: Tr.tr("Save")
            onClicked: root.saved()
        }
    }

    component Separator: StyledRect {
        Layout.fillHeight: true
        Layout.topMargin: Tokens.padding.small
        Layout.bottomMargin: Tokens.padding.small
        implicitWidth: 1
        color: Qt.alpha(root.look.ink, 0.3)
    }
}
