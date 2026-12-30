// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (modules/waffle/polkit/WPolkitContent.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../../../styles/windows"

Rectangle {
    id: contentRoot

    required property var services
    property string dialogScreenName: ""
    signal dismissRequested()

    // The last question while the window fades out
    readonly property var ask: contentRoot.services?.polkit?.active ? contentRoot.services.polkit : contentRoot.services?.polkit?.asked ?? contentRoot.services?.polkit ?? null
    readonly property bool responseVisible: Boolean(contentRoot.services?.polkit?.responseVisible)
    readonly property string iconName: String(contentRoot.ask?.iconName ?? "")
    readonly property string rawMessage: String(contentRoot.ask?.message ?? "").trim()
    readonly property string rawPrompt: String(contentRoot.ask?.prompt ?? "").trim()
    readonly property string errorText: String(contentRoot.services?.polkit?.error ?? "").trim()
    readonly property string myScreenName: String((QsWindow.window as QsWindow)?.screen?.name ?? "")
    readonly property bool showDialogHere: contentRoot.dialogScreenName === "" || contentRoot.myScreenName === "" || contentRoot.myScreenName === contentRoot.dialogScreenName
    readonly property bool canSubmit: contentRoot.rawPrompt === "" || inputField.text.length > 0
    readonly property color errorColor: Looks.dark ? "#FF99A4" : "#C42B1C"

    // Set by the window, once it is on the screen
    property bool shown: false
    property bool detailsShown: false
    readonly property string actionId: String(contentRoot.ask?.actionId ?? "")
    readonly property string identity: String(contentRoot.ask?.identity ?? "")
    readonly property string programPath: String(contentRoot.ask?.programPath ?? "")
    readonly property string programName: String(contentRoot.ask?.programName ?? "")
    // Only for our own programs, checked by the service: what is wanted, in words
    readonly property string says: String(contentRoot.ask?.says ?? "")
    readonly property string command: String(contentRoot.ask?.command ?? "")

    onRawMessageChanged: contentRoot.detailsShown = false

    onErrorTextChanged: {
        if (contentRoot.errorText !== "") {
            inputField.text = "";
            if (contentRoot.showDialogHere)
                inputField.forceActiveFocus();
        }
    }

    onShowDialogHereChanged: {
        if (contentRoot.showDialogHere)
            inputField.forceActiveFocus();
    }

    function tr(text: string): string {
        return contentRoot.services?.i18n ? contentRoot.services.i18n.tr(text) : text;
    }

    function submitResponse(): void {
        if (!contentRoot.canSubmit)
            return;
        const pw = inputField.text;
        inputField.text = "";
        if (contentRoot.services?.polkit && typeof contentRoot.services.polkit.submit === "function")
            contentRoot.services.polkit.submit(pw);
        if (!Boolean(contentRoot.services?.polkit?.active))
            contentRoot.dismissRequested();
    }

    color: "transparent"
    focus: contentRoot.showDialogHere

    Keys.onEscapePressed: contentRoot.dismissRequested()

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
            property real dragOffsetX: 0
            property real dragOffsetY: 0

            visible: contentRoot.showDialogHere
            opacity: contentRoot.shown ? 1 : 0
            scale: contentRoot.shown ? 1 : 0.92

            Behavior on opacity {
                NumberAnimation {
                    duration: contentRoot.shown ? Motion.panelOut : Motion.fade * 1.5
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: Motion.menuIn
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.1, 0.9, 0.2, 1, 1, 1]
                }
            }
            radius: Looks.radius.large
            borderColor: Looks.dark ? "#26FFFFFF" : "#1F000000"
            x: Math.max(8, Math.min(scrim.width - dialog.width - 8, Math.round((scrim.width - dialog.width) / 2 + dialog.dragOffsetX)))
            y: Math.max(8, Math.min(scrim.height - dialog.height - 8, Math.round((scrim.height - dialog.height) / 2 + dialog.dragOffsetY)))

            DragHandler {
                id: dragHandler

                property real startOffsetX: 0
                property real startOffsetY: 0

                target: null
                onActiveChanged: {
                    if (dragHandler.active) {
                        dragHandler.startOffsetX = dialog.dragOffsetX;
                        dragHandler.startOffsetY = dialog.dragOffsetY;
                    }
                }
                xAxis.onActiveValueChanged: {
                    if (dragHandler.active)
                        dialog.dragOffsetX = Math.round(dragHandler.startOffsetX + dragHandler.xAxis.activeValue);
                }
                yAxis.onActiveValueChanged: {
                    if (dragHandler.active)
                        dialog.dragOffsetY = Math.round(dragHandler.startOffsetY + dragHandler.yAxis.activeValue);
                }
            }

            contentItem: WPanelPageColumn {
                id: dialogColumn

                BodyRectangle {
                    id: headerRect

                    Layout.fillWidth: true
                    Layout.preferredWidth: dialog.dialogWidth
                    implicitWidth: dialog.dialogWidth
                    implicitHeight: headerContent.implicitHeight
                    color: Looks.tinted(Looks.dark ? "#202020" : "#E6E6E6")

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
                        onClicked: contentRoot.dismissRequested()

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
                            font.pixelSize: 12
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
                    color: Looks.dark ? "#2C2C2C" : "#FFFFFF"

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
                                text: (contentRoot.says !== "" ? String(contentRoot.ask?.ours?.name ?? "") : "") || contentRoot.programName || contentRoot.programPath || contentRoot.tr("Authentication Required")
                            }
                        }

                        WText {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            horizontalAlignment: Text.AlignLeft
                            font.pixelSize: 14
                            font.weight: Looks.font.weight.regular
                            lineHeight: 20
                            lineHeightMode: Text.FixedHeight
                            color: Looks.colors.fg
                            textFormat: Text.PlainText
                            text: contentRoot.says !== "" ? contentRoot.says : contentRoot.rawMessage !== ""
                                ? contentRoot.rawMessage
                                : contentRoot.tr("Administrator privileges are required to perform this action.")
                        }

                        WText {
                            Layout.fillWidth: true
                            visible: contentRoot.detailsShown
                            wrapMode: Text.WrapAnywhere
                            horizontalAlignment: Text.AlignLeft
                            font.pixelSize: 14
                            lineHeight: 20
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
                                font.pixelSize: 14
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
                                font.pixelSize: 14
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
                                ? (Looks.dark ? "#1F1F1F" : "#FFFFFF")
                                : (Looks.dark ? "#0FFFFFFF" : "#B3FFFFFF")
                            border.width: 1
                            border.color: Looks.dark ? "#18FFFFFF" : "#14000000"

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
                                    focus: contentRoot.showDialogHere
                                    font.pixelSize: 14
                                    font.weight: Looks.font.weight.regular
                                    color: Looks.colors.fg
                                    echoMode: (contentRoot.responseVisible || revealBtn.down) ? TextInput.Normal : TextInput.Password
                                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                                    onAccepted: contentRoot.submitResponse()
                                    KeyNavigation.tab: yesButton.enabled ? yesButton : noButton

                                    Keys.onEscapePressed: contentRoot.dismissRequested()

                                    WText {
                                        anchors {
                                            left: parent.left
                                            verticalCenter: parent.verticalCenter
                                        }
                                        visible: inputField.text.length === 0
                                        text: contentRoot.rawPrompt !== "" ? contentRoot.rawPrompt : contentRoot.tr("Password")
                                        font.pixelSize: 14
                                        color: Looks.colors.subfg
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.NoButton
                                        cursorShape: Qt.IBeamCursor
                                    }

                                    Component.onCompleted: {
                                        if (contentRoot.showDialogHere)
                                            inputField.forceActiveFocus();
                                    }

                                    Connections {
                                        target: contentRoot.services?.polkit ?? null

                                        function onActiveChanged(): void {
                                            inputField.text = "";
                                            if (contentRoot.services?.polkit?.active && contentRoot.showDialogHere)
                                                inputField.forceActiveFocus();
                                        }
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
                                    : (Looks.dark ? "#8BFFFFFF" : "#72000000")
                            }
                        }

                        WText {
                            Layout.fillWidth: true
                            visible: contentRoot.errorText !== ""
                            wrapMode: Text.Wrap
                            horizontalAlignment: Text.AlignLeft
                            text: contentRoot.errorText
                            color: contentRoot.errorColor
                            font.pixelSize: 12
                            lineHeight: 16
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
                    color: Looks.tinted(Looks.dark ? "#202020" : "#F3F3F3")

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
                            onClicked: contentRoot.submitResponse()
                        }

                        DialogActionButton {
                            id: noButton

                            Layout.fillWidth: true
                            labelText: contentRoot.tr("No")
                            accentStyle: true
                            KeyNavigation.tab: inputField
                            onClicked: contentRoot.dismissRequested()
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
        Keys.onEscapePressed: contentRoot.dismissRequested()

        background: Rectangle {
            radius: Looks.radius.medium
            color: {
                if (!actBtn.enabled)
                    return Looks.dark ? "#0AFFFFFF" : "#0A000000";
                if (actBtn.accentStyle) {
                    if (actBtn.down)
                        return Looks.colors.accentActive;
                    if (actBtn.hovered)
                        return Looks.colors.accentHover;
                    return Looks.colors.accent;
                }
                if (actBtn.down)
                    return Looks.dark ? "#08FFFFFF" : "#0A000000";
                if (actBtn.hovered)
                    return Looks.dark ? "#16FFFFFF" : "#0D000000";
                return Looks.dark ? "#0FFFFFFF" : "#FFFFFF";
            }
            border.width: actBtn.accentStyle && actBtn.enabled ? 0 : 1
            border.color: actBtn.enabled
                ? (Looks.dark ? "#18FFFFFF" : "#18000000")
                : (Looks.dark ? "#10FFFFFF" : "#10000000")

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
            font.pixelSize: 14
            font.weight: Looks.font.weight.regular
            color: {
                if (!actBtn.enabled)
                    return Looks.dark ? "#5DFFFFFF" : "#5C000000";
                if (actBtn.accentStyle)
                    return Looks.colors.accentFg;
                return Looks.colors.fg;
            }
        }
    }
}
