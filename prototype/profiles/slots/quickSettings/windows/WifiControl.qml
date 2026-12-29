// Adapted from end-4/dots-hyprland (waffle/actionCenter/wifi/WifiControl.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../styles/windows"

Item {
    id: root

    required property var services
    required property var bus
    property string screenName: ""

    signal backRequested()

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    readonly property var net: root.services?.network ?? null
    readonly property string problem: String(root.net?.wifiProblem ?? "")

    Component.onCompleted: {
        root.net?.clearError();
        root.net?.watch(true);
    }
    Component.onDestruction: root.net?.watch(false)

    function openSettings(): void {
        root.bus?.close("quickSettings", root.screenName);
        root.services?.session?.openSettings("network");
    }

    WPanelPageColumn {
        anchors.fill: parent

        BodyRectangle {
            implicitHeight: 400
            implicitWidth: 358

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 4
                spacing: 4

                ColumnLayout {
                    implicitHeight: headerRow.implicitHeight
                    Layout.fillWidth: true
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        HeaderRow {
                            id: headerRow

                            Layout.fillWidth: true
                            title: root.tr("Wi-Fi")
                            onBackRequested: root.backRequested()
                        }

                        WSwitch {
                            Layout.rightMargin: 12
                            visible: !["adapter", "service", "switch"].includes(root.problem)
                            checked: Boolean(root.net?.wifiEnabled)
                            onToggled: {
                                root.net?.setWifi(checked);
                                // It shows what the engine did, not what was asked
                                checked = Qt.binding(() => Boolean(root.net?.wifiEnabled));
                            }
                        }
                    }

                    FadeLoader {
                        Layout.leftMargin: -4
                        Layout.rightMargin: -4
                        Layout.fillWidth: true
                        shown: Boolean(root.services?.network?.scanning ?? false)
                        visible: true
                        sourceComponent: WIndeterminateProgressBar {}
                    }
                }

                StyledListView {
                    id: listView

                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    animateAppearance: false
                    clip: true
                    spacing: 4

                    model: ScriptModel {
                        values: root.services?.network?.networks ?? []
                        objectProp: "ssid"
                    }

                    delegate: WWifiNetworkItem {
                        id: netItem

                        required property var modelData

                        wifiNetwork: netItem.modelData
                        services: root.services
                        onSettingsRequested: root.openSettings()
                        width: ListView.view ? ListView.view.width : listView.width
                    }

                    WText {
                        visible: listView.count === 0
                        anchors.centerIn: parent
                        width: parent.width - 48
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        color: Looks.colors.subfg
                        text: root.net?.wifiProblemText || (root.net?.scanning ? root.tr("Looking for networks...") : root.tr("No networks found"))
                    }
                }
            }
        }

        WPanelSeparator {}

        FooterRectangle {
            WTextButton {
                visible: typeof root.services?.session?.openSettings === "function"
                anchors {
                    verticalCenter: parent.verticalCenter
                    left: parent.left
                }
                text: root.tr("More Wi-Fi settings")
                onClicked: root.openSettings()
            }

            WBorderlessButton {
                anchors {
                    verticalCenter: parent.verticalCenter
                    right: parent.right
                    rightMargin: 12
                }
                enabled: root.problem === "" && !root.net?.scanning
                onClicked: {
                    if (root.services?.network?.rescan)
                        root.services.network.rescan();
                }

                contentItem: FluentIcon {
                    icon: "arrow-counterclockwise"
                }
            }
        }
    }
}
