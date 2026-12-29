// Adapted from end-4/dots-hyprland (waffle/actionCenter/bluetooth/BluetoothControl.qml), GPL-3.0-only.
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

    readonly property var bt: root.services?.bluetooth ?? null

    // Paired ones first; the first of each group carries its title
    readonly property var rows: {
        const all = root.bt?.devices ?? [];
        const paired = all.filter(d => d.paired || d.connected);
        const found = all.filter(d => !d.paired && !d.connected && d.name);
        const titled = (list, title) => list.map((d, i) => Object.assign({ title: i === 0 ? title : "" }, d));
        return [...titled(paired, root.tr("Paired devices")), ...titled(found, root.tr("Not paired"))];
    }

    // Looks for new devices while it is open
    Component.onCompleted: {
        root.bt?.clearError();
        root.bt?.watch(true);
    }
    Component.onDestruction: root.bt?.watch(false)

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
                            title: root.tr("Bluetooth")
                            onBackRequested: root.backRequested()
                        }

                        WSwitch {
                            Layout.rightMargin: 12
                            visible: Boolean(root.bt?.available)
                            enabled: !root.bt?.busy
                            checked: Boolean(root.bt?.enabled)
                            onToggled: {
                                root.bt?.setEnabled(checked);
                                checked = Qt.binding(() => Boolean(root.bt?.enabled));
                            }
                        }
                    }

                    FadeLoader {
                        Layout.leftMargin: -4
                        Layout.rightMargin: -4
                        Layout.fillWidth: true
                        shown: Boolean(root.services?.bluetooth?.discovering ?? false)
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
                        values: root.rows
                        objectProp: "id"
                    }

                    delegate: BluetoothDeviceItem {
                        id: devItem

                        required property var modelData

                        device: devItem.modelData
                        services: root.services
                        width: ListView.view ? ListView.view.width : listView.width
                    }

                    WText {
                        visible: listView.count === 0
                        anchors.centerIn: parent
                        width: parent.width - 48
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        color: Looks.colors.subfg
                        text: root.bt?.problemText || (root.bt?.discovering ? root.tr("Looking for devices...") : root.tr("No devices found"))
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
                text: root.tr("More Bluetooth settings")
                onClicked: {
                    if (root.bus)
                        root.bus.close("quickSettings", root.screenName);
                    if (typeof root.services?.session?.openSettings === "function")
                        root.services.session.openSettings("bluetooth");
                }
            }

            WBorderlessButton {
                anchors {
                    verticalCenter: parent.verticalCenter
                    right: parent.right
                    rightMargin: 12
                }
                enabled: Boolean(root.services?.bluetooth?.enabled ?? false) && !Boolean(root.services?.bluetooth?.discovering ?? false)
                onClicked: {
                    if (root.services?.bluetooth?.setDiscovering)
                        root.services.bluetooth.setDiscovering(true);
                }

                contentItem: FluentIcon {
                    icon: "arrow-counterclockwise"
                }
            }
        }
    }
}
