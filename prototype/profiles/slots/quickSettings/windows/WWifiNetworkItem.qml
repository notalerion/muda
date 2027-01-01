// Adapted from end-4/dots-hyprland (waffle/actionCenter/wifi/WWifiNetworkItem.qml), GPL-3.0-only.
// Steps as in Windows 11: open the row, "Connect automatically" and Connect, then the key.
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import QtQuick.Layouts
import "../../../styles/windows"

ExpandableChoiceButton {
    id: root

    required property int index
    required property var wifiNetwork
    required property var services

    list: ListView.view

    readonly property var net: root.services?.network ?? null
    readonly property bool isActive: Boolean(root.wifiNetwork?.active ?? false)
    readonly property bool isConnecting: Boolean(root.wifiNetwork?.connecting ?? false)
    readonly property bool isSecured: Boolean(root.wifiNetwork?.secured ?? false)
    readonly property bool isKnown: Boolean(root.wifiNetwork?.known ?? false)
    readonly property string refusedText: root.isActive ? "" : String(root.wifiNetwork?.refusedText ?? "")
    readonly property int strength: Number(root.wifiNetwork?.strength ?? 0)
    readonly property string ssid: String(root.wifiNetwork?.ssid ?? "")
    readonly property string connectError: String(root.net?.connectErrorSsid ?? "") === root.ssid ? String(root.net?.connectError ?? "") : ""

    // The key is asked for after Connect, and again when it was wrong
    property bool asksKey: false

    signal settingsRequested

    function tr(text: string): string {
        return root.services?.i18n ? root.services.i18n.tr(text) : text;
    }

    function connectNow(): void {
        if (root.wifiNetwork?.needsKey && !root.asksKey) {
            root.asksKey = true;
            return;
        }
        if (root.asksKey && keyField.text.length < (root.wifiNetwork?.shortestKey ?? 8))
            return;
        const key = keyField.text;
        Secret.wipe(keyField);
        root.net?.connect(root.ssid, key, root.isKnown ? undefined : automatic.checked);
    }

    function reset(): void {
        Secret.wipe(keyField);
        root.asksKey = false;
    }

    // An open row is never cut off at the end of the list
    onHeightChanged: {
        if (root.expanded && !root.isActive)
            ListView.view?.positionViewAtIndex(root.index, ListView.Contain);
    }
    Component.onCompleted: root.expanded = root.isActive
    onIsActiveChanged: root.reset()
    onExpandedChanged: {
        if (!root.expanded)
            root.reset();
    }
    onConnectErrorChanged: {
        if (root.connectError === "")
            return;
        root.expanded = true;
        if (root.net?.connectErrorKind !== "password") {
            root.asksKey = false;
            return;
        }
        root.asksKey = true;
        keyField.forceActiveFocus();
    }

    contentItem: RowLayout {
        spacing: 12

        FluentIcon {
            Layout.topMargin: 5
            Layout.bottomMargin: 5
            Layout.alignment: Qt.AlignTop
            icon: "wifi-1"
            implicitSize: 26
            color: Looks.colors.inactiveIcon

            FluentIcon {
                icon: WIcons.wifiIconForStrength(root.strength)
                implicitSize: 26

                FluentIcon {
                    anchors {
                        right: parent.right
                        bottom: parent.bottom
                    }
                    visible: root.isSecured
                    icon: "lock-closed"
                    filled: true
                    implicitSize: 12
                }
            }
        }

        ColumnLayout {
            Layout.topMargin: statusText.visible ? 0 : 8
            Layout.bottomMargin: root.expanded ? 6 : statusText.visible ? 0 : 8
            Layout.alignment: Qt.AlignTop
            Layout.fillWidth: true
            spacing: 0

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    WText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.pixelSize: Looks.font.pixelSize.large
                        text: root.ssid
                        textFormat: Text.PlainText
                    }

                    WText {
                        id: statusText

                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.pixelSize: Looks.font.pixelSize.large
                        color: Looks.colors.subfg
                        visible: root.isActive || root.isConnecting || root.expanded || root.refusedText !== ""
                        text: {
                            if (root.isConnecting)
                                return root.tr("Connecting...");
                            if (!root.isActive)
                                return root.refusedText || (root.isSecured ? root.tr("Secured") : root.tr("Open"));
                            if (root.net?.type === "wifi" && root.net?.online === false)
                                return root.net.internetText;
                            return root.isSecured ? root.tr("Connected, secured") : root.tr("Connected, open");
                        }
                    }
                }

                WPanelIconButton {
                    visible: root.isActive
                    implicitWidth: 32
                    implicitHeight: 32
                    iconName: "info"
                    onClicked: root.settingsRequested()
                }
            }

            FadeLoader {
                Layout.topMargin: 8
                Layout.fillWidth: true
                shown: root.isConnecting
                visible: root.isConnecting
                sourceComponent: WIndeterminateProgressBar {}
            }

            WText {
                Layout.topMargin: 8
                Layout.fillWidth: true
                visible: root.expanded && root.connectError !== "" && !root.isConnecting
                color: Looks.dark ? "#FF99A4" : "#C42B1C" // WinUI SystemFillColorCritical
                font.pixelSize: Looks.font.pixelSize.large
                wrapMode: Text.Wrap
                text: root.connectError
            }

            WText {
                Layout.topMargin: 8
                Layout.fillWidth: true
                visible: root.expanded && text !== ""
                font.pixelSize: Looks.font.pixelSize.large
                wrapMode: Text.Wrap
                text: root.net?.repairOf(String(root.wifiNetwork?.ssid ?? ""), root.isActive) ?? ""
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
                text: root.tr("Open sign-in page")
                onClicked: root.net.openPortal()
            }

            WText {
                Layout.topMargin: 8
                Layout.fillWidth: true
                visible: keyField.visible && root.connectError === ""
                font.pixelSize: Looks.font.pixelSize.large
                wrapMode: Text.Wrap
                text: root.tr("Enter the network security key")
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
                // A list gives the keyboard to its current row at each move of a row: https://github.com/qt/qtdeclarative/blob/6.12/src/quick/items/qquickitemview.cpp#L1854
                onActiveFocusChanged: {
                    if (activeFocus)
                        root.ListView.view.currentIndex = -1;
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
                text: root.services?.layouts?.passwordNote ?? ""
            }

            PanelCheckBox {
                id: automatic

                Layout.topMargin: 10
                visible: root.expanded && !root.isActive && !root.isConnecting && !root.asksKey
                text: root.tr("Connect automatically")
                checked: Boolean(root.wifiNetwork?.autoconnect ?? true)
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
                    text: again.sure ? root.tr("Press again") : root.tr("Forget")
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
                    enabled: !root.asksKey || keyField.text.length >= (root.wifiNetwork?.shortestKey ?? 8)
                    text: root.isActive ? root.tr("Disconnect") : root.asksKey ? root.tr("Next") : root.tr("Connect")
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
                    text: root.tr("Cancel")
                    onClicked: {
                        root.net?.clearError();
                        root.reset();
                    }
                }
            }
        }
    }
}
