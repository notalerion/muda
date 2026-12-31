pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.services

ColumnLayout {
    id: root

    required property PopoutState popouts

    readonly property bool shouldBeVisible: root.popouts.currentName === "wirelesspassword"
    readonly property string ssid: root.popouts.passwordSsid
    readonly property bool connecting: root.ssid !== "" && Nmcli.joiningSsid === root.ssid
    property string failure: ""
    readonly property bool failed: root.failure !== ""

    function join(): void {
        if (root.ssid === "" || root.connecting || passwordContainer.passwordBuffer === "")
            return;
        root.failure = "";
        Nmcli.joinWifi(root.ssid, passwordContainer.passwordBuffer, null);
    }

    function closeDialog(): void {
        root.popouts.currentName = "network";
    }

    spacing: Tokens.spacing.medium
    implicitWidth: 400
    implicitHeight: content.implicitHeight + Tokens.padding.extraLargeIncreased
    enabled: shouldBeVisible
    focus: enabled

    Component.onCompleted: passwordContainer.forceActiveFocus()

    onShouldBeVisibleChanged: {
        if (!shouldBeVisible)
            return;
        passwordContainer.passwordBuffer = "";
        root.failure = "";
        passwordContainer.forceActiveFocus();
    }

    Keys.onEscapePressed: closeDialog()

    Connections {
        function onJoined(ssid: string, kind: string): void {
            if (!root.shouldBeVisible || ssid !== root.ssid)
                return;
            if (kind === "")
                return root.closeDialog();
            passwordContainer.passwordBuffer = "";
            root.failure = NetworkSignIn.describe(kind);
        }

        target: Nmcli
    }

    StyledRect {
        Layout.fillWidth: true
        Layout.preferredWidth: 400
        implicitHeight: content.implicitHeight + Tokens.padding.extraLargeIncreased
        radius: Tokens.rounding.large
        color: Colours.tPalette.surfaceContainer
        opacity: root.shouldBeVisible ? 1 : 0
        scale: root.shouldBeVisible ? 1 : 0.7

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Behavior on scale {
            Anim {}
        }

        ColumnLayout {
            id: content

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Tokens.padding.large

            spacing: Tokens.spacing.medium

            MaterialIcon {
                Layout.alignment: Qt.AlignHCenter
                text: "lock"
                fontStyle: Tokens.font.icon.builders.extraLarge.scale(2).build()
            }

            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: Tr.tr("Enter password")
                font: Tokens.font.body.builders.large.weight(Font.Medium).build()
            }

            StyledText {
                id: networkNameText

                Layout.alignment: Qt.AlignHCenter
                // TRANSLATORS: %1 = the network SSID
                text: root.ssid ? Tr.tr("Network: %1").arg(root.ssid) : Tr.tr("Unknown network")
                color: Colours.palette.onSurfaceVariant
                font: Tokens.font.body.small
            }

            StyledText {
                id: statusText

                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: Tokens.spacing.small
                visible: root.connecting || root.failed
                text: root.failed ? root.failure : Tr.tr("Connecting...")
                color: root.failed ? Colours.palette.error : Colours.palette.onSurfaceVariant
                font: Tokens.font.body.builders.small.weight(Font.Normal).build()
                wrapMode: Text.WordWrap
                Layout.maximumWidth: parent.width - Tokens.padding.extraLargeIncreased
            }

            FocusScope {
                id: passwordContainer

                property string passwordBuffer: ""

                objectName: "passwordContainer"
                Layout.topMargin: Tokens.spacing.largeIncreased
                Layout.fillWidth: true
                implicitHeight: Math.max(48, charList.implicitHeight + Tokens.padding.medium * 2)
                focus: true
                activeFocusOnTab: true

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) {
                        event.accepted = false;
                        return;
                    }

                    if (event.text.length > 0)
                        root.failure = "";

                    if (event.key === Qt.Key_Enter || event.key === Qt.Key_Return) {
                        root.join();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Backspace) {
                        if (event.modifiers & Qt.ControlModifier) {
                            passwordBuffer = "";
                        } else {
                            passwordBuffer = passwordBuffer.slice(0, -1);
                        }
                        event.accepted = true;
                    } else if (event.text && event.text.length > 0) {
                        if (event.key === Qt.Key_Tab) {
                            event.accepted = false;
                            return;
                        }
                        passwordBuffer += event.text;
                        event.accepted = true;
                    }
                }

                StyledRect {
                    anchors.fill: parent
                    radius: Tokens.rounding.large
                    color: passwordContainer.activeFocus ? Qt.lighter(Colours.tPalette.surfaceContainer, 1.05) : Colours.tPalette.surfaceContainer
                    border.width: passwordContainer.activeFocus || root.failed ? 4 : (root.shouldBeVisible ? 1 : 0)
                    border.color: {
                        if (root.failed) {
                            return Colours.palette.error;
                        }
                        if (passwordContainer.activeFocus) {
                            return Colours.palette.primary;
                        }
                        return root.shouldBeVisible ? Colours.palette.outline : "transparent";
                    }

                    Behavior on border.color {
                        CAnim {}
                    }

                    Behavior on border.width {
                        CAnim {}
                    }

                    Behavior on color {
                        CAnim {}
                    }
                }

                StateLayer {
                    hoverEnabled: false
                    cursorShape: Qt.IBeamCursor
                    radius: Tokens.rounding.large
                    onClicked: passwordContainer.forceActiveFocus()
                }

                StyledText {
                    id: placeholder

                    anchors.centerIn: parent
                    text: Tr.tr("Password")
                    color: Colours.palette.onSurfaceVariant
                    font: Tokens.font.mono.medium
                    opacity: passwordContainer.passwordBuffer ? 0 : 1

                    Behavior on opacity {
                        Anim {
                            type: Anim.DefaultEffects
                        }
                    }
                }

                ListView {
                    id: charList

                    readonly property int fullWidth: count * (implicitHeight + spacing) - spacing

                    anchors.centerIn: parent
                    implicitWidth: fullWidth
                    implicitHeight: Tokens.font.body.medium.pointSize

                    orientation: Qt.Horizontal
                    spacing: Tokens.spacing.extraSmall
                    interactive: false

                    model: ScriptModel {
                        values: passwordContainer.passwordBuffer.split("")
                    }

                    delegate: StyledRect {
                        id: ch

                        implicitWidth: implicitHeight
                        implicitHeight: charList.implicitHeight

                        color: Colours.palette.onSurface
                        radius: Tokens.rounding.medium / 2

                        opacity: 0
                        scale: 0
                        Component.onCompleted: {
                            opacity = 1;
                            scale = 1;
                        }
                        ListView.onRemove: removeAnim.start()

                        SequentialAnimation {
                            id: removeAnim

                            PropertyAction {
                                target: ch
                                property: "ListView.delayRemove"
                                value: true
                            }
                            ParallelAnimation {
                                Anim {
                                    type: Anim.DefaultEffects
                                    target: ch
                                    property: "opacity"
                                    to: 0
                                }
                                Anim {
                                    target: ch
                                    property: "scale"
                                    to: 0.5
                                }
                            }
                            PropertyAction {
                                target: ch
                                property: "ListView.delayRemove"
                                value: false
                            }
                        }

                        Behavior on opacity {
                            Anim {
                                type: Anim.DefaultEffects
                            }
                        }

                        Behavior on scale {
                            Anim {
                                type: Anim.FastSpatial
                            }
                        }
                    }

                    Behavior on implicitWidth {
                        Anim {}
                    }
                }
            }

            RowLayout {
                Layout.topMargin: Tokens.spacing.medium
                Layout.fillWidth: true
                spacing: Tokens.spacing.medium

                TextButton {
                    id: cancelButton

                    Layout.fillWidth: true
                    Layout.minimumHeight: Tokens.font.body.medium.pointSize + Tokens.padding.medium * 2
                    inactiveColour: Colours.palette.secondaryContainer
                    inactiveOnColour: Colours.palette.onSecondaryContainer
                    text: Tr.trCtx("Cancel", "button")

                    onClicked: root.closeDialog()
                }

                TextButton {
                    id: connectButton

                    Layout.fillWidth: true
                    Layout.minimumHeight: Tokens.font.body.medium.pointSize + Tokens.padding.medium * 2
                    inactiveColour: Colours.palette.primary
                    inactiveOnColour: Colours.palette.onPrimary
                    text: root.connecting ? Tr.tr("Connecting...") : Tr.tr("Connect")
                    enabled: passwordContainer.passwordBuffer.length > 0 && !root.connecting
                    onClicked: root.join()
                }
            }
        }
    }
}
