// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (modules/waffle/polkit/WPolkitContent.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.pieces as Pieces
import "../../../styles/windows"

Pieces.PasswordContent {
    id: contentRoot

    readonly property color errorColor: Looks.dark ? "#FF99A4" : "#C42B1C"
    readonly property string actionId: String(contentRoot.ask?.actionId ?? "")
    readonly property string identity: String(contentRoot.ask?.identity ?? "")
    readonly property string programPath: String(contentRoot.ask?.programPath ?? "")
    readonly property string programName: String(contentRoot.ask?.programName ?? "")

    field: inputField

    Rectangle {
        id: scrim

        anchors.fill: parent
        // The desktop stays in sight behind it, dimmed
        color: ColorUtils.transparentize("#000000", contentRoot.shown ? 0.3 : 1)

        Behavior on color {
            ColorAnimation {
                duration: contentRoot.shown ? Motion.panelOut : Motion.fade * 1.5
            }
        }

        WPane {
            id: dialog

            readonly property int dialogWidth: Math.min(456, Math.max(280, scrim.width - 32))

            opacity: contentRoot.shown ? 1 : 0
            scale: contentRoot.shown ? 1 : 0.92

            Behavior on opacity {
                NumberAnimation {
                    duration: contentRoot.shown ? Motion.panelOut : Motion.fade * 1.5
                }
            }
            Behavior on scale {
                Move {
                    duration: Motion.menuIn
                    curve: Motion.settle
                }
            }
            radius: Looks.radius.large
            borderColor: Looks.contrast ? Looks.colors.line : Looks.dark ? "#26FFFFFF" : "#1F000000"
            x: Math.max(8, Math.min(scrim.width - dialog.width - 8, Math.round((scrim.width - dialog.width) / 2 + dragHandler.persistentTranslation.x)))
            y: Math.max(8, Math.min(scrim.height - dialog.height - 8, Math.round((scrim.height - dialog.height) / 2 + dragHandler.persistentTranslation.y)))

            DragHandler {
                id: dragHandler

                target: null
            }

            contentItem: WPanelPageColumn {
                id: dialogColumn

                BodyRectangle {
                    id: headerRect

                    Layout.fillWidth: true
                    Layout.preferredWidth: dialog.dialogWidth
                    implicitWidth: dialog.dialogWidth
                    implicitHeight: headerContent.implicitHeight
                    color: Looks.contrast ? Looks.colors.bg0Base : Looks.tinted(Looks.dark ? "#202020" : "#E6E6E6")

                    // Windows 11 caption close button: 46x32 flush top-right, 10px 1px-stroke glyph,
                    // no colour at rest, #C42B1C hover with white glyph, clipped to 8px dialog corner.
                    AbstractButton {
                        id: captionCloseBtn

                        z: 2
                        anchors {
                            top: headerRect.top
                            right: headerRect.right
                        }
                        width: 46
                        height: 32
                        hoverEnabled: true
                        onClicked: contentRoot.cancel()

                        background: Rectangle {
                            color: captionCloseBtn.down
                                ? Looks.colors.dangerActive
                                : captionCloseBtn.hovered
                                    ? Looks.colors.danger
                                    : "transparent"
                        }

                        contentItem: Item {
                            FluentIcon {
                                anchors.centerIn: parent
                                icon: "dismiss"
                                implicitSize: 16
                                color: (captionCloseBtn.hovered || captionCloseBtn.down) ? "#FFFFFF" : Looks.colors.fg
                            }
                        }
                    }

                    ColumnLayout {
                        id: headerContent

                        anchors {
                            left: headerRect.left
                            right: headerRect.right
                            leftMargin: 24
                            rightMargin: 24
                        }
                        spacing: 12

                        WText {
                            Layout.topMargin: 16
                            Layout.rightMargin: 32
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignLeft
                            text: contentRoot.tr("User Account Control")
                            font.pixelSize: Looks.text(12)
                            font.weight: Looks.font.weight.regular
                            color: Looks.colors.fg
                        }

                        WText {
                            Layout.fillWidth: true
                            Layout.bottomMargin: 20
                            horizontalAlignment: Text.AlignLeft
                            wrapMode: Text.Wrap
                            text: contentRoot.tr("Do you want to allow this app to make changes to your device?")
                            font.pixelSize: 20
                            font.weight: Looks.font.weight.regular
                            lineHeight: 28
                            lineHeightMode: Text.FixedHeight
                            color: Looks.colors.fg
                        }
                    }
                }

                BodyRectangle {
                    id: dialogBody

                    Layout.fillWidth: true
                    Layout.preferredWidth: dialog.dialogWidth
                    implicitWidth: dialog.dialogWidth
                    implicitHeight: bodyContent.implicitHeight + 44
                    color: Looks.contrast ? Looks.colors.bg1Base : Looks.dark ? "#2C2C2C" : "#FFFFFF"

                    ColumnLayout {
                        id: bodyContent

                        anchors {
                            left: dialogBody.left
                            right: dialogBody.right
                            top: dialogBody.top
                            leftMargin: 24
                            rightMargin: 24
                            topMargin: 20
                        }
                        spacing: 14

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12

                            Item {
                                implicitWidth: 32
                                implicitHeight: 32

                                WAppIcon {
                                    id: shieldAppIcon

                                    anchors.centerIn: parent
                                    iconName: String(contentRoot.ask?.programIcon ?? "") || contentRoot.iconName || "security-high"
                                    services: contentRoot.services
                                    implicitSize: 32
                                    tryCustomIcon: false
                                    visible: shieldAppIcon.source.toString() !== ""
                                }

                                FluentIcon {
                                    anchors.centerIn: parent
                                    visible: shieldAppIcon.source.toString() === ""
                                    icon: "window-shield"
                                    implicitSize: 32
                                    color: Looks.colors.accent
                                }
                            }

                            WText {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignLeft
                                elide: Text.ElideMiddle
                                font.pixelSize: 18
                                font.weight: Looks.font.weight.regular
                                color: Looks.colors.fg
                                text: contentRoot.ownName || contentRoot.programName || contentRoot.programPath || contentRoot.tr("Authentication Required")
                            }
                        }

                        WText {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            horizontalAlignment: Text.AlignLeft
                            font.pixelSize: Looks.text(14)
                            font.weight: Looks.font.weight.regular
                            lineHeight: Looks.text(20)
                            lineHeightMode: Text.FixedHeight
                            color: Looks.colors.fg
                            textFormat: Text.PlainText
                            text: contentRoot.wish
                        }

                        WText {
                            Layout.fillWidth: true
                            visible: contentRoot.detailsShown
                            wrapMode: Text.WrapAnywhere
                            horizontalAlignment: Text.AlignLeft
                            font.pixelSize: Looks.text(14)
                            lineHeight: Looks.text(20)
                            lineHeightMode: Text.FixedHeight
                            color: Looks.colors.fg
                            textFormat: Text.PlainText
                            maximumLineCount: 12
                            elide: Text.ElideRight
                            text: [contentRoot.command !== "" ? `${contentRoot.tr("Command:")} ${contentRoot.command}` : contentRoot.programPath !== "" ? `${contentRoot.tr("Program location:")} ${contentRoot.programPath}` : "", contentRoot.actionId !== "" ? `${contentRoot.tr("Action:")} ${contentRoot.actionId}` : ""].filter(Boolean).join("\n")
                        }

                        AbstractButton {
                            id: detailsLink

                            visible: contentRoot.programPath !== "" || contentRoot.actionId !== ""
                            hoverEnabled: true
                            focusPolicy: Qt.NoFocus
                            onClicked: contentRoot.detailsShown = !contentRoot.detailsShown

                            contentItem: WText {
                                text: contentRoot.detailsShown ? contentRoot.tr("Hide details") : contentRoot.tr("Show more details")
                                font.pixelSize: Looks.text(14)
                                font.underline: detailsLink.hovered
                                color: Looks.dark ? "#99EBFF" : "#003E92"
                            }
                        }

                        // Whose password it is
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: 4
                            visible: contentRoot.identity !== ""
                            spacing: 12

                            Rectangle {
                                implicitWidth: 40
                                implicitHeight: 40
                                radius: 20
                                color: "#E6E6E6"

                                FluentIcon {
                                    anchors.centerIn: parent
                                    icon: "person-picture"
                                    implicitSize: 28
                                    color: "#868686"
                                }
                            }

                            WText {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignLeft
                                elide: Text.ElideRight
                                text: contentRoot.identity
                                font.pixelSize: Looks.text(14)
                                color: Looks.colors.fg
                            }
                        }

                        // Fluent 2 password box: 32px height, 4px radius, subtle 1px border, 2px bottom accent bar on focus.
                        Rectangle {
                            id: passwordBox

                            Layout.fillWidth: true
                            Layout.topMargin: 4
                            implicitHeight: 32
                            radius: Looks.radius.medium
                            clip: true
                            color: inputField.activeFocus
                                ? (Looks.contrast ? Looks.colors.inputBg : Looks.dark ? "#1F1F1F" : "#FFFFFF")
                                : (Looks.contrast ? Looks.colors.inputBg : Looks.dark ? "#0FFFFFFF" : "#B3FFFFFF")
                            border.width: 1
                            border.color: Looks.contrast ? Looks.colors.line : Looks.dark ? "#18FFFFFF" : "#14000000"

                            RowLayout {
                                anchors {
                                    fill: parent
                                    leftMargin: 10
                                    rightMargin: 4
                                    topMargin: 2
                                    bottomMargin: 4
                                }
                                spacing: 4

                                WTextInput {
                                    id: inputField

                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    verticalAlignment: TextInput.AlignVCenter
                                    focus: true
                                    font.pixelSize: Looks.text(14)
                                    font.weight: Looks.font.weight.regular
                                    color: Looks.colors.fg
                                    echoMode: (contentRoot.responseVisible || revealBtn.down) ? TextInput.Normal : TextInput.Password
                                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                                    onAccepted: contentRoot.submit()
                                    KeyNavigation.tab: yesButton.enabled ? yesButton : noButton

                                    Keys.onEscapePressed: contentRoot.cancel()

                                    WText {
                                        anchors {
                                            left: parent.left
                                            verticalCenter: parent.verticalCenter
                                        }
                                        visible: inputField.text.length === 0
                                        text: contentRoot.rawPrompt !== "" ? contentRoot.rawPrompt : contentRoot.tr("Password")
                                        font.pixelSize: Looks.text(14)
                                        color: Looks.colors.subfg
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.NoButton
                                        cursorShape: Qt.IBeamCursor
                                    }
                                }

                                AbstractButton {
                                    id: revealBtn

                                    visible: !contentRoot.responseVisible && inputField.text.length > 0
                                    implicitWidth: 26
                                    implicitHeight: 24
                                    hoverEnabled: true

                                    background: Rectangle {
                                        radius: Looks.radius.small
                                        color: revealBtn.down
                                            ? Looks.colors.bg2Active
                                            : revealBtn.hovered
                                                ? Looks.colors.bg2Hover
                                                : "transparent"
                                    }

                                    contentItem: Item {
                                        FluentIcon {
                                            anchors.centerIn: parent
                                            icon: "eye"
                                            genuine: true
                                            implicitSize: 16
                                            color: Looks.colors.fg
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    bottom: parent.bottom
                                }
                                height: inputField.activeFocus ? 2 : 1
                                color: inputField.activeFocus
                                    ? Looks.colors.accent
                                    : (Looks.contrast ? Looks.colors.controlBg : Looks.dark ? "#8BFFFFFF" : "#72000000")
                            }
                        }

                        WText {
                            Layout.fillWidth: true
                            visible: text !== ""
                            wrapMode: Text.Wrap
                            horizontalAlignment: Text.AlignLeft
                            text: contentRoot.keysNote
                            color: Looks.colors.fg
                            font.pixelSize: Looks.text(12)
                        }

                        WText {
                            Layout.fillWidth: true
                            visible: contentRoot.errorText !== ""
                            wrapMode: Text.Wrap
                            horizontalAlignment: Text.AlignLeft
                            text: contentRoot.errorText
                            color: contentRoot.errorColor
                            font.pixelSize: Looks.text(12)
                            lineHeight: Looks.text(16)
                            lineHeightMode: Text.FixedHeight
                        }
                    }
                }

                BodyRectangle {
                    id: footerRect

                    Layout.fillWidth: true
                    Layout.preferredWidth: dialog.dialogWidth
                    implicitWidth: dialog.dialogWidth
                    implicitHeight: 80
                    color: Looks.contrast ? Looks.colors.bg0Base : Looks.tinted(Looks.dark ? "#202020" : "#F3F3F3")

                    RowLayout {
                        anchors {
                            fill: footerRect
                            margins: 24
                        }
                        spacing: 8
                        uniformCellSizes: true

                        DialogActionButton {
                            id: yesButton

                            Layout.fillWidth: true
                            labelText: contentRoot.tr("Yes")
                            enabled: contentRoot.canSubmit
                            accentStyle: false
                            KeyNavigation.tab: noButton
                            onClicked: contentRoot.submit()
                        }

                        DialogActionButton {
                            id: noButton

                            Layout.fillWidth: true
                            labelText: contentRoot.tr("No")
                            accentStyle: true
                            KeyNavigation.tab: inputField
                            onClicked: contentRoot.cancel()
                        }
                    }
                }
            }
        }
    }

    component DialogActionButton: AbstractButton {
        id: actBtn

        required property string labelText
        property bool accentStyle: false

        implicitHeight: 32
        hoverEnabled: true

        Keys.onReturnPressed: actBtn.clicked()
        Keys.onEnterPressed: actBtn.clicked()
        Keys.onEscapePressed: contentRoot.cancel()

        background: Rectangle {
            radius: Looks.radius.medium
            color: {
                if (!actBtn.enabled)
                    return Looks.contrast ? Looks.colors.bg1Base : Looks.dark ? "#0AFFFFFF" : "#0A000000";
                if (actBtn.accentStyle) {
                    if (actBtn.down)
                        return Looks.colors.accentActive;
                    if (actBtn.hovered)
                        return Looks.colors.accentHover;
                    return Looks.colors.accent;
                }
                if (actBtn.down)
                    return Looks.contrast ? Looks.colors.rowActive : Looks.dark ? "#08FFFFFF" : "#0A000000";
                if (actBtn.hovered)
                    return Looks.contrast ? Looks.colors.rowHover : Looks.dark ? "#16FFFFFF" : "#0D000000";
                return Looks.contrast ? Looks.colors.bg1Base : Looks.dark ? "#0FFFFFFF" : "#FFFFFF";
            }
            border.width: actBtn.accentStyle && actBtn.enabled ? 0 : 1
            border.color: actBtn.enabled
                ? (Looks.contrast ? Looks.colors.line : Looks.dark ? "#18FFFFFF" : "#18000000")
                : (Looks.contrast ? Looks.colors.line : Looks.dark ? "#10FFFFFF" : "#10000000")

            Rectangle {
                visible: actBtn.activeFocus
                anchors {
                    fill: parent
                    margins: -2
                }
                radius: Looks.radius.medium + 2
                color: "transparent"
                border.width: 2
                border.color: Looks.colors.fg
            }
        }

        contentItem: WText {
            text: actBtn.labelText
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: Looks.text(14)
            font.weight: Looks.font.weight.regular
            color: {
                if (!actBtn.enabled)
                    return Looks.colors.disabled;
                if (actBtn.accentStyle)
                    return Looks.colors.accentFg;
                return Looks.colors.fg;
            }
        }
    }
}
