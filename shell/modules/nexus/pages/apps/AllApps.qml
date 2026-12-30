pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.utils
import qs.modules.nexus.common

PageBase {
    id: root

    title: Tr.tr("All apps")
    isSubPage: true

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
            values: [...Programs.list].sort((a, b) => a.name.localeCompare(b.name))
        }

        delegate: ConnectedRect {
            id: appItem

            required property DesktopEntry modelData
            required property int index

            first: index === 0
            last: index === list.count - 1
            implicitHeight: appRow.implicitHeight + appRow.anchors.margins * 2

            StateLayer {
                onClicked: {
                    root.nState.selectedApp = appItem.modelData;
                    root.nState.openSubPage(2);
                }
            }

            RowLayout {
                id: appRow

                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.medium

                IconImage {
                    asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
                    implicitSize: Math.round(Tokens.font.icon.large.pointSize * 1.8)
                    source: Icons.apps.icon(appItem.modelData.icon ?? "") || Icons.appPicture(appItem.modelData.id ?? "")
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: appItem.modelData.name
                        font: Tokens.font.body.small
                        elide: Text.ElideRight
                    }

                    StyledText {
                        Layout.fillWidth: true
                        visible: text
                        text: (appItem.modelData.comment || appItem.modelData.genericName) ?? ""
                        color: Colours.palette.onSurfaceVariant
                        font: Tokens.font.label.small
                        elide: Text.ElideRight
                    }
                }

                MaterialIcon {
                    visible: Strings.testRegexList(GlobalConfig.launcher.favouriteApps, appItem.modelData.id)
                    text: "favorite"
                    fill: 1
                    color: Colours.palette.primary
                    fontStyle: Tokens.font.icon.small
                }

                MaterialIcon {
                    text: "chevron_right"
                    color: Colours.palette.onSurfaceVariant
                    fontStyle: Tokens.font.icon.medium
                }
            }
        }
    }
}
