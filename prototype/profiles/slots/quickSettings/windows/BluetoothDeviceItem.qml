// Adapted from end-4/dots-hyprland (waffle/actionCenter/bluetooth/BluetoothDeviceItem.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

Column {
    id: root

    required property int index
    required property var modelData
    readonly property var bt: Looks.services?.bluetooth ?? null
    readonly property bool isConnected: Boolean(root.modelData?.connected)
    readonly property bool isPaired: Boolean(root.modelData?.paired)
    readonly property var pairing: root.bt?.pairing?.id === root.modelData?.id ? root.bt.pairing : null
    readonly property bool isBusy: Boolean(root.modelData?.connecting) || root.pairing !== null
    readonly property string step: root.pairing?.step ?? ""
    readonly property string error: root.bt?.errorId === root.modelData?.id ? root.bt.error : ""
    readonly property int percent: root.modelData?.percent ?? -1

    width: ListView.view?.width ?? 0

    onHeightChanged: {
        if (row.expanded)
            ListView.view?.positionViewAtIndex(root.index, ListView.Contain);
    }
    onPairingChanged: {
        if (root.pairing)
            row.expanded = true;
    }

    SectionText {
        visible: text !== ""
        leftPadding: 12
        topPadding: 8
        bottomPadding: 8
        text: root.modelData?.title ?? ""
    }

    LinkRow {
        id: row

        width: root.width
        list: root.ListView.view
        gap: 14
        room: 9
        name: root.modelData?.name || Looks.tr("Unknown device")
        status: {
            if (root.pairing)
                return Looks.tr("Pairing...");
            if (root.modelData?.disconnecting)
                return Looks.tr("Disconnecting...");
            if (root.modelData?.connecting)
                return Looks.tr("Connecting...");
            return root.isConnected ? Looks.tr("Connected") : root.isPaired ? Looks.tr("Paired") : "";
        }
        shown: row.expanded || root.pairing !== null

        sign: FluentIcon {
            icon: WIcons.bluetoothDeviceIcon(root.modelData)
        }

        beside: [
            WText {
                visible: root.percent >= 0
                font.pixelSize: Looks.font.pixelSize.large
                text: `${root.percent}%`
            },
            FluentIcon {
                visible: root.percent >= 0
                icon: root.percent >= 95 ? "battery-full" : `battery-${Math.min(9, Math.max(0, Math.round(root.percent / 10)))}`
            }
        ]

        inside: ColumnLayout {
            spacing: 0

            RowNote {
                visible: row.expanded && ["confirm", "type", "enter"].includes(root.step)
                text: root.bt?.pairingText ?? ""
            }

            WText {
                Layout.topMargin: 6
                visible: row.expanded && root.step !== "" && text !== ""
                font.pixelSize: 24
                font.weight: Looks.font.weight.stronger
                font.letterSpacing: 2
                text: root.pairing?.code ?? ""
            }

            WTextField {
                id: codeField

                Layout.topMargin: 8
                Layout.fillWidth: true
                visible: root.step === "enter"
                maximumLength: 16
                onVisibleChanged: {
                    if (visible)
                        forceActiveFocus();
                }
                onActiveFocusChanged: {
                    if (activeFocus)
                        root.ListView.view.currentIndex = -1;
                }
                onAccepted: yes.clicked()
            }

            RowNote {
                visible: row.expanded && root.error !== "" && !root.isBusy
                color: Looks.dark ? "#FF99A4" : "#C42B1C" // WinUI SystemFillColorCritical
                text: root.error
            }

            RowLayout {
                Layout.topMargin: 12
                Layout.fillWidth: true
                visible: row.expanded && (root.pairing !== null || !root.isBusy)
                spacing: 8

                Item {
                    Layout.fillWidth: yes.visible !== no.visible
                }

                PanelButton {
                    id: yes

                    Layout.fillWidth: no.visible
                    visible: root.step !== "wait" && root.step !== "type"
                    accent: !root.isConnected
                    text: {
                        if (root.step === "confirm")
                            return Looks.tr("Yes");
                        if (root.step === "enter")
                            return Looks.tr("OK");
                        if (root.isConnected)
                            return Looks.tr("Disconnect");
                        if (root.error !== "" && root.bt.errorAgain)
                            return Looks.tr("Try again");
                        return root.isPaired ? Looks.tr("Connect") : Looks.tr("Pair");
                    }
                    onClicked: {
                        if (root.step === "confirm") {
                            root.bt.answerPairing(true);
                        } else if (root.step === "enter") {
                            root.bt.answerPairing(codeField.text);
                            codeField.text = "";
                        } else {
                            root.bt.toggleDevice(root.modelData.id);
                        }
                    }
                }

                PanelButton {
                    id: no

                    Layout.fillWidth: yes.visible
                    visible: root.pairing !== null
                    text: root.step === "confirm" ? Looks.tr("No") : Looks.tr("Cancel")
                    onClicked: root.bt.answerPairing(false)
                }
            }
        }
    }
}
