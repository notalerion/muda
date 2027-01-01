import QtQuick
import QtQuick.Layouts
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.effects

StyledRect {
    id: root

    required property Toast modelData
    readonly property var look: {
        const c = Colours.palette;
        switch (root.modelData.type) {
        case Toast.Success:
            return { ground: c.successContainer, edge: c.success, sign: c.success, onSign: c.onSuccess, words: c.onSuccessContainer };
        case Toast.Warning:
            return { ground: c.secondary, edge: c.secondaryContainer, sign: c.secondaryContainer, onSign: c.onSecondaryContainer, words: c.onSecondary };
        case Toast.Error:
            return { ground: c.errorContainer, edge: c.error, sign: c.error, onSign: c.onError, words: c.onErrorContainer };
        default:
            return { ground: c.surface, edge: c.outlineVariant, sign: c.surfaceContainerHigh, onSign: c.onSurfaceVariant, words: c.onSurface };
        }
    }

    anchors.left: parent.left
    anchors.right: parent.right
    implicitHeight: layout.implicitHeight + Tokens.padding.large

    radius: Tokens.rounding.large
    color: root.look.ground
    border.width: 1
    border.color: Qt.alpha(root.look.edge, 0.3)

    Elevation {
        anchors.fill: parent
        radius: parent.radius
        opacity: parent.opacity
        z: -1
        level: 3
    }

    RowLayout {
        id: layout

        anchors.fill: parent
        anchors.margins: Tokens.padding.small
        anchors.leftMargin: Tokens.padding.medium
        anchors.rightMargin: Tokens.padding.medium
        spacing: Tokens.spacing.medium

        StyledRect {
            radius: Tokens.rounding.large
            color: root.look.sign

            implicitWidth: implicitHeight
            implicitHeight: icon.implicitHeight + Tokens.padding.large

            MaterialIcon {
                id: icon

                anchors.centerIn: parent
                text: root.modelData.icon
                color: root.look.onSign
                fontStyle: Tokens.font.icon.builders.large.scale(1.2).build()
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                id: title

                Layout.fillWidth: true
                text: Tr.trMarked(root.modelData.title)
                color: root.look.words
                font: Tokens.font.title.small
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: Tr.trMarked(root.modelData.message)
                color: root.look.words
                opacity: 0.8
                elide: Text.ElideRight
            }
        }
    }

    Behavior on border.color {
        CAnim {}
    }
}
