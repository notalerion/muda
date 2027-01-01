import QtQuick
import Quickshell
import Quickshell.Widgets
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.services
import qs.utils
import qs.modules.launcher.services
import qs.modules.nexus

Item {
    id: root

    required property DesktopEntry modelData
    required property ScreenState screenState

    signal menuAsked(x: real, y: real)

    function launch(): void {
        Apps.launch(root.modelData);
        root.screenState.launcher = false;
    }

    implicitHeight: Tokens.sizes.launcher.itemHeight

    anchors.left: parent?.left
    anchors.right: parent?.right

    StateLayer {
        radius: Tokens.rounding.large
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: event => {
            if (event?.button === Qt.RightButton)
                return root.menuAsked(event.x, event.y);
            root.launch();
        }
    }

    Item {
        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.medium
        anchors.rightMargin: Tokens.padding.medium
        anchors.margins: Tokens.padding.small

        IconImage {
            id: icon

            asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
            source: Icons.apps.icon(root.modelData?.icon ?? "") || Icons.appPicture(root.modelData?.id ?? "")
            implicitSize: parent.height * 0.8

            anchors.verticalCenter: parent.verticalCenter
        }

        Item {
            anchors.left: icon.right
            anchors.leftMargin: Tokens.spacing.medium
            anchors.verticalCenter: icon.verticalCenter

            implicitWidth: parent.width - icon.width - favouriteIcon.width
            implicitHeight: name.implicitHeight + comment.implicitHeight

            StyledText {
                id: name

                text: root.modelData?.name ?? ""
                font: Tokens.font.body.medium
            }

            Row {
                visible: NewPrograms.has(root.modelData?.id ?? "")
                anchors.left: name.right
                anchors.leftMargin: Tokens.spacing.medium
                anchors.verticalCenter: name.verticalCenter
                spacing: Tokens.spacing.small

                StyledRect {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: 6
                    implicitHeight: 6
                    radius: Tokens.rounding.full
                    color: Colours.palette.primary
                }

                StyledText {
                    text: Tr.tr("New")
                    font: Tokens.font.body.small
                    color: Colours.palette.primary
                }
            }

            StyledText {
                id: comment

                text: [SettingsKit.services?.twice.wordOf(root.modelData?.id ?? ""), root.modelData?.comment || root.modelData?.genericName || root.modelData?.name].filter(Boolean).join(" · ")
                font: Tokens.font.body.small
                color: Colours.palette.onSurfaceVariant

                elide: Text.ElideRight
                width: root.width - icon.width - favouriteIcon.width - Tokens.rounding.extraLargeIncreased

                anchors.top: name.bottom
            }
        }

        Loader {
            id: favouriteIcon

            asynchronous: true
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: parent.right
            active: root.modelData && Strings.testRegexList(GlobalConfig.launcher.favouriteApps, root.modelData.id)

            sourceComponent: MaterialIcon {
                text: "favorite"
                fill: 1
                color: Colours.palette.primary
            }
        }
    }
}
