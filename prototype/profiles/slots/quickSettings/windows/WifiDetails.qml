// SPDX-License-Identifier: GPL-3.0-only
// From: WWifiNetworkItem.qml, its open part (end-4/dots-hyprland, waffle/actionCenter/wifi)
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import QtQuick.Layouts
import "../../../styles/windows"

ColumnLayout {
    id: root

    required property var row

    readonly property var net: root.row.net
    readonly property var network: root.row.modelData
    readonly property string ssid: root.row.name
    readonly property string connectError: root.row.connectError
    readonly property bool expanded: root.row.expanded
    readonly property bool isActive: root.row.isActive
    readonly property bool isConnecting: root.row.isConnecting
    readonly property bool isKnown: Boolean(root.network?.known)
    property bool asksKey: false

    function connectNow(): void {
        if (root.network?.needsKey && !root.asksKey) {
            root.asksKey = true;
            return;
        }
        if (root.asksKey && keyField.text.length < (root.network?.shortestKey ?? 8))
            return;
        const key = keyField.text;
        Secret.wipe(keyField);
        root.net?.connect(root.ssid, key, root.isKnown ? undefined : automatic.checked);
    }

    function reset(): void {
        Secret.wipe(keyField);
        root.asksKey = false;
    }

    function askAgain(): void {
        root.asksKey = root.net?.connectErrorKind === "password";
        if (root.asksKey)
            keyField.forceActiveFocus();
    }

    spacing: 0

    onIsActiveChanged: root.reset()
    onExpandedChanged: {
        if (!root.expanded)
            root.reset();
    }

    RowNote {
        visible: root.expanded && root.connectError !== "" && !root.isConnecting
        color: Looks.dark ? "#FF99A4" : "#C42B1C" // WinUI SystemFillColorCritical
        text: root.connectError
    }

    RowNote {
        visible: root.expanded && text !== ""
        text: root.net?.repairOf(root.ssid, root.isActive) ?? ""
    }

    PanelButton {
        Layout.topMargin: 8
        Layout.fillWidth: true
        visible: root.expanded && root.connectError !== "" && !root.isConnecting && root.net.connectFix !== ""
        text: root.net?.connectFix ?? ""
        onClicked: root.net.fixConnect()
    }

    PanelButton {
        Layout.topMargin: 8
        Layout.fillWidth: true
        visible: root.isActive && Boolean(root.net?.canSignIn)
        enabled: !root.net?.portalOpen
        accent: true
        text: Looks.tr("Open sign-in page")
        onClicked: root.net.openPortal()
    }

    RowNote {
        visible: keyField.visible && root.connectError === ""
        text: Looks.tr("Enter the network security key")
    }

    WTextField {
        id: keyField

        Layout.topMargin: 8
        Layout.fillWidth: true
        visible: root.expanded && root.asksKey && !root.isActive && !root.isConnecting
        rightPadding: 36
        echoMode: reveal.down ? TextInput.Normal : TextInput.Password
        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
        onVisibleChanged: {
            if (visible)
                forceActiveFocus();
        }
        Component.onDestruction: Secret.wipe(keyField)
        // A list gives the keyboard to its current row at each move of a row: https://github.com/qt/qtdeclarative/blob/6.12/src/quick/items/qquickitemview.cpp#L1854
        onActiveFocusChanged: {
            if (activeFocus)
                root.row.list.currentIndex = -1;
        }
        onAccepted: root.connectNow()

        WPanelIconButton {
            id: reveal

            anchors {
                right: parent.right
                rightMargin: 2
                verticalCenter: parent.verticalCenter
            }
            visible: keyField.text !== ""
            focusPolicy: Qt.NoFocus
            implicitWidth: 28
            implicitHeight: 28
            iconSize: 16
            iconName: "eye"
        }
    }

    WText {
        Layout.topMargin: 6
        Layout.fillWidth: true
        visible: keyField.visible && text !== ""
        wrapMode: Text.Wrap
        text: Looks.services?.layouts?.passwordNote ?? ""
    }

    PanelCheckBox {
        id: automatic

        Layout.topMargin: 10
        visible: root.expanded && !root.isActive && !root.isConnecting && !root.asksKey
        text: Looks.tr("Connect automatically")
        checked: Boolean(root.network?.autoconnect ?? true)
        onToggled: {
            if (root.isKnown)
                root.net?.setAutoconnect(root.ssid, checked);
        }
    }

    RowLayout {
        Layout.topMargin: 12
        Layout.fillWidth: true
        visible: root.expanded && !root.isConnecting
        spacing: 8

        Item {
            Layout.fillWidth: !root.asksKey && !(root.isKnown && !root.isActive)
        }

        PanelButton {
            Layout.fillWidth: true
            visible: !root.isActive && root.isKnown && !root.asksKey
            text: again.sure ? Looks.tr("Press again") : Looks.tr("Forget")
            onClicked: {
                if (again.press())
                    root.net?.forget(root.ssid);
            }

            SecondPress {
                id: again

                about: [root.ssid, root.expanded, root.isActive, root.asksKey].join()
            }
        }

        PanelButton {
            Layout.fillWidth: root.asksKey || root.isKnown && !root.isActive
            accent: !root.isActive
            enabled: !root.asksKey || keyField.text.length >= (root.network?.shortestKey ?? 8)
            text: root.isActive ? Looks.tr("Disconnect") : root.asksKey ? Looks.tr("Next") : Looks.tr("Connect")
            onClicked: {
                if (root.isActive)
                    root.net?.disconnect();
                else
                    root.connectNow();
            }
        }

        PanelButton {
            Layout.fillWidth: true
            visible: root.asksKey && !root.isActive
            text: Looks.tr("Cancel")
            onClicked: {
                root.net?.clearError();
                root.reset();
            }
        }
    }
}
