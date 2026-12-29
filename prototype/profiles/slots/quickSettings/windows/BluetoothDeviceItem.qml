// Adapted from end-4/dots-hyprland (waffle/actionCenter/bluetooth/BluetoothDeviceItem.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

Column {
    id: root

    required property int index
    required property var device
    required property var services

    readonly property var bt: root.services?.bluetooth ?? null
    readonly property string deviceId: String(root.device?.id ?? "")
    readonly property bool isConnected: Boolean(root.device?.connected)
    readonly property bool isPaired: Boolean(root.device?.paired)
    readonly property bool isBusy: Boolean(root.device?.connecting) || root.pairing !== null
    readonly property var pairing: root.bt?.pairing?.id === root.deviceId ? root.bt.pairing : null
    readonly property string step: String(root.pairing?.step ?? "")
    readonly property string error: root.bt?.errorId === root.deviceId ? String(root.bt?.error ?? "") : ""
    readonly property real battery: Number(root.device?.battery ?? -1)
    readonly property int percent: Math.round(root.battery * 100)

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    // An open row is never cut off at the end of the list
    onHeightChanged: {
        if (row.expanded)
            ListView.view?.positionViewAtIndex(root.index, ListView.Contain);
    }

    SectionText {
        visible: text !== ""
        leftPadding: 12
        topPadding: 8
        bottomPadding: 8
        text: String(root.device?.title ?? "")
    }

    ExpandableChoiceButton {
        id: row

        width: root.width

        Connections {
            target: root

            function onPairingChanged(): void {
                if (root.pairing)
                    row.expanded = true;
            }
        }

        contentItem: RowLayout {
            spacing: 14

            FluentIcon {
                Layout.topMargin: 9
                Layout.alignment: Qt.AlignTop
                icon: WIcons.bluetoothDeviceIcon(root.device)
                implicitSize: 20
            }

            ColumnLayout {
                Layout.alignment: Qt.AlignTop
                Layout.bottomMargin: row.expanded ? 6 : 0
                Layout.fillWidth: true
                spacing: 0

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    ColumnLayout {
                        Layout.topMargin: statusText.visible ? 0 : 9
                        Layout.bottomMargin: statusText.visible ? 0 : 9
                        Layout.fillWidth: true
                        spacing: 0

                        WText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            font.pixelSize: Looks.font.pixelSize.large
                            text: String(root.device?.name || root.tr("Unknown device"))
                            textFormat: Text.PlainText
                        }

                        WText {
                            id: statusText

                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            font.pixelSize: Looks.font.pixelSize.large
                            color: Looks.colors.subfg
                            visible: text !== ""
                            text: {
                                if (root.pairing)
                                    return root.tr("Pairing...");
                                if (root.device?.disconnecting)
                                    return root.tr("Disconnecting...");
                                if (root.device?.connecting)
                                    return root.tr("Connecting...");
                                return root.isConnected ? root.tr("Connected") : root.isPaired ? root.tr("Paired") : "";
                            }
                        }
                    }

                    WText {
                        visible: root.battery >= 0
                        font.pixelSize: Looks.font.pixelSize.large
                        text: `${root.percent}%`
                    }

                    FluentIcon {
                        visible: root.battery >= 0
                        icon: root.percent >= 95 ? "battery-full" : `battery-${Math.min(9, Math.max(0, Math.round(root.percent / 10)))}`
                        implicitSize: 20
                    }
                }

                // The question or the code of pairing
                WText {
                    Layout.topMargin: 8
                    Layout.fillWidth: true
                    visible: row.expanded && ["confirm", "type", "enter"].includes(root.step)
                    font.pixelSize: Looks.font.pixelSize.large
                    wrapMode: Text.Wrap
                    text: {
                        if (root.step === "type")
                            return root.tr("Type this code on the device, then press Enter there.");
                        if (root.step === "enter")
                            return root.tr("Enter the code that the device shows.");
                        return root.pairing?.code ? root.tr("Does the device show the same code?") : root.tr("Allow this device to connect?");
                    }
                }

                WText {
                    Layout.topMargin: 6
                    visible: row.expanded && root.step !== "" && text !== ""
                    font.pixelSize: 24
                    font.weight: Looks.font.weight.stronger
                    font.letterSpacing: 2
                    text: String(root.pairing?.code ?? "")
                }

                WTextField {
                    id: codeField

                    Layout.topMargin: 8
                    Layout.fillWidth: true
                    visible: root.step === "enter"
                    maximumLength: 16
                    onAccepted: yes.clicked()
                }

                WText {
                    Layout.topMargin: 8
                    Layout.fillWidth: true
                    visible: row.expanded && root.error !== "" && !root.isBusy
                    color: Looks.dark ? "#FF99A4" : "#C42B1C" // WinUI SystemFillColorCritical
                    font.pixelSize: Looks.font.pixelSize.large
                    wrapMode: Text.Wrap
                    text: root.error
                }

                RowLayout {
                    Layout.topMargin: 12
                    Layout.fillWidth: true
                    visible: row.expanded && (root.pairing !== null || !root.isBusy)
                    spacing: 8

                    Item {
                        Layout.fillWidth: yes.visible === no.visible ? false : true
                    }

                    PanelButton {
                        id: yes

                        Layout.fillWidth: no.visible
                        visible: root.step !== "wait" && root.step !== "type"
                        accent: !root.isConnected
                        text: {
                            if (root.step === "confirm")
                                return root.tr("Yes");
                            if (root.step === "enter")
                                return root.tr("OK");
                            return root.isConnected ? root.tr("Disconnect") : root.isPaired ? root.tr("Connect") : root.tr("Pair");
                        }
                        onClicked: {
                            if (root.step === "confirm") {
                                root.bt.answerPairing(true);
                            } else if (root.step === "enter") {
                                root.bt.answerPairing(codeField.text);
                                codeField.text = "";
                            } else {
                                root.bt?.toggleDevice(root.deviceId);
                            }
                        }
                    }

                    PanelButton {
                        id: no

                        Layout.fillWidth: yes.visible
                        visible: root.pairing !== null
                        text: root.step === "confirm" ? root.tr("No") : root.tr("Cancel")
                        onClicked: root.bt?.answerPairing(false)
                    }
                }
            }
        }
    }
}
