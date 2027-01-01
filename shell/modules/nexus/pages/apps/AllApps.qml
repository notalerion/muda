pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Models
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.utils
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    title: Tr.tr("All apps")

    LazyListView {
        id: list

        anchors.horizontalCenter: parent?.horizontalCenter
        anchors.top: parent?.top
        width: root.cappedWidth
        implicitHeight: contentHeight

        spacing: Tokens.spacing.extraSmall / 2
        estimatedItemHeight: 64
        cacheBuffer: 400
        useCustomViewport: true
        viewport: Qt.rect(0, Math.max(0, root.flickable.contentY), width, Math.max(200, root.flickable.height))

        model: ScriptModel {
            values: [...ProgramFiles.list].sort((a, b) => a.name.localeCompare(b.name))
        }

        delegate: ConnectedRect {
            id: appItem

            required property Program modelData
            required property int index

            first: index === 0
            last: index === list.count - 1
            implicitHeight: appRow.implicitHeight + appRow.anchors.margins * 2

            StateLayer {
                onClicked: {
                    root.nState.selectedApp = appItem.modelData;
                    root.nState.openSubPage("apps/AppInfo.qml");
                }
            }

            ProgramWords {
                id: appRow

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                app: appItem.modelData
                about: [SettingsKit.services?.twice.wordOf(appItem.modelData.id), appItem.modelData.comment || appItem.modelData.genericName].filter(Boolean).join(" · ")

                MaterialIcon {
                    text: "chevron_right"
                    color: Colours.palette.onSurfaceVariant
                    fontStyle: Tokens.font.icon.medium
                }
            }
        }
    }
}
