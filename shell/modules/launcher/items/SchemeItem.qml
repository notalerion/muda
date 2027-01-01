import QtQuick
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.modules.launcher.services // qmllint disable unused-imports

LauncherRow {
    id: root

    required property Schemes.Scheme modelData
    required property var list

    onStarted: root.modelData?.onClicked(root.list)
    name.text: root.modelData?.flavour ?? ""
    desc: root.modelData?.name ?? ""

    readonly property SchemeOpener opener: SchemeOpener {
        name: root.modelData?.name ?? ""
        flavour: root.modelData?.flavour ?? ""
        mode: !root.modelData || root.modelData.modes.includes(Colours.mode) ? Colours.mode : root.modelData.modes[0]
    }

    StyledRect {
        id: preview

        anchors.verticalCenter: parent.verticalCenter

        border.width: 1
        border.color: Qt.alpha(root.opener.palette.outline, 0.5)

        color: root.opener.palette.surface
        radius: Tokens.rounding.full
        implicitWidth: parent.height * 0.8
        implicitHeight: parent.height * 0.8

        Item {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.right: parent.right

            implicitWidth: parent.implicitWidth / 2
            clip: true

            StyledRect {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.right: parent.right

                implicitWidth: preview.implicitWidth
                color: root.opener.palette.primary
                radius: Tokens.rounding.full
            }
        }
    }

    end: Loader {
        asynchronous: true
        anchors.verticalCenter: parent.verticalCenter

        active: root.modelData?.name === Colours.scheme && root.modelData?.flavour === Colours.flavour

        sourceComponent: MaterialIcon {
            text: "check"
            color: Colours.palette.onSurfaceVariant
            fontStyle: Tokens.font.icon.large
        }
    }
}
