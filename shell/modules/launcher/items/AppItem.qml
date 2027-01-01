import QtQuick
import Quickshell
import Quickshell.Widgets
import Caelestia.Models
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.services
import qs.utils
import qs.modules.launcher.services
import qs.modules.nexus

LauncherRow {
    id: root

    required property var modelData
    required property ScreenState screenState
    readonly property var program: root.modelData?.entry ?? null

    onStarted: {
        Apps.launch(ProgramFiles.byId(root.modelData.id));
        root.screenState.launcher = false;
    }
    buttons: Qt.LeftButton | Qt.RightButton
    name.text: root.modelData?.name ?? ""
    desc: [SettingsKit.services?.twice.wordOf(root.modelData?.id ?? ""), root.program?.comment || root.program?.genericName || root.modelData?.name].filter(Boolean).join(" · ")

    IconImage {
        asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
        source: Icons.apps.icon(root.program?.icon ?? "") || Icons.appPicture(root.modelData?.id ?? "")
        implicitSize: parent.height * 0.8
        anchors.verticalCenter: parent.verticalCenter
    }

    beside: Row {
        visible: NewPrograms.has(root.modelData?.id ?? "")
        anchors.left: root.name.right
        anchors.leftMargin: Tokens.spacing.medium
        anchors.verticalCenter: root.name.verticalCenter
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

    end: Loader {
        asynchronous: true
        anchors.verticalCenter: parent.verticalCenter
        active: root.modelData && Strings.testRegexList(GlobalConfig.launcher.favouriteApps, root.modelData.id)

        sourceComponent: MaterialIcon {
            text: "favorite"
            fill: 1
            color: Colours.palette.primary
        }
    }
}
