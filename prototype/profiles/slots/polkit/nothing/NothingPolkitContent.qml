// SPDX-License-Identifier: GPL-3.0-or-later
// Nothing/Glyph permission prompt content: monochrome rounded dialog, 32-dot identity ring,
// pill password field (sensitive-data hints, plain text only, never logs/stores passwords).
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/nothing"

Item {
    id: contentRoot

    required property var services
    required property GlyphTheme theme
    property bool showDialogHere: true
    property bool shown: true

    signal dismissRequested()

    // The last question while the window fades out
    readonly property var ask: contentRoot.services?.polkit?.active ? contentRoot.services.polkit : contentRoot.services?.polkit?.asked ?? contentRoot.services?.polkit ?? null
    readonly property bool responseVisible: Boolean(contentRoot.services?.polkit?.responseVisible)
    readonly property string iconName: String(contentRoot.ask?.iconName ?? "").trim()
    readonly property string rawMessage: String(contentRoot.ask?.message ?? "").trim()
    readonly property string rawPrompt: String(contentRoot.ask?.prompt ?? "").trim()
    readonly property string errorText: String(contentRoot.services?.polkit?.error ?? "").trim()
    // Only for our own programs, checked by the service: what is wanted, in words
    readonly property string says: String(contentRoot.ask?.says ?? "")
    readonly property string command: String(contentRoot.ask?.command ?? "")
    property bool detailsShown: false
    readonly property bool hasError: contentRoot.errorText !== ""
    readonly property bool canSubmit: contentRoot.rawPrompt === "" || inputField.text.length > 0

    function tr(text: string): string {
        return contentRoot.services?.i18n ? contentRoot.services.i18n.tr(text) : text;
    }

    function clearAndCancel(): void {
        inputField.text = "";
        contentRoot.dismissRequested();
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

    onRawMessageChanged: contentRoot.detailsShown = false

    onErrorTextChanged: {
        if (contentRoot.errorText !== "") {
            inputField.text = "";
            shakeAnim.restart();
            if (contentRoot.showDialogHere)
                inputField.forceActiveFocus();
        }
    }

    onShowDialogHereChanged: {
        if (contentRoot.showDialogHere)
            inputField.forceActiveFocus();
    }

    Component.onDestruction: {
        inputField.text = "";
    }

    focus: contentRoot.showDialogHere
    Keys.onEscapePressed: contentRoot.clearAndCancel()

    // Fullscreen monochrome scrim across every monitor
    Rectangle {
        id: scrim

        opacity: contentRoot.shown ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: contentRoot.shown ? Motion.panelIn : Motion.panelOut
            }
        }

        anchors.fill: parent
        color: contentRoot.theme.fade(contentRoot.theme.bg, contentRoot.theme.light ? 0.78 : 0.84)

        // Centered draggable Nothing dialog on the focused monitor only
        Rectangle {
            id: dialog

            readonly property int dialogWidth: Math.min(440, Math.max(280, scrim.width - 32))
            property real dragOffsetX: 0
            property real dragOffsetY: 0
            property real shakeOffset: 0

            visible: contentRoot.showDialogHere
            scale: contentRoot.shown ? 1 : 0.94

            Behavior on scale {
                NumberAnimation {
                    duration: Motion.glide
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Motion.enter
                }
            }

            width: dialog.dialogWidth
            height: dialogCol.implicitHeight + 48
            radius: 28
            color: contentRoot.theme.s1
            border {
                width: 1
                color: contentRoot.hasError ? contentRoot.theme.danger : contentRoot.theme.s3
            }
            x: Math.max(8, Math.min(scrim.width - dialog.width - 8, Math.round((scrim.width - dialog.width) / 2 + dialog.dragOffsetX + dialog.shakeOffset)))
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

            SequentialAnimation {
                id: shakeAnim

                loops: 2

                NumberAnimation {
                    target: dialog
                    property: "shakeOffset"
                    to: -9
                    duration: 45
                }
                NumberAnimation {
                    target: dialog
                    property: "shakeOffset"
                    to: 9
                    duration: 70
                }
                NumberAnimation {
                    target: dialog
                    property: "shakeOffset"
                    to: 0
                    duration: 45
                }
            }

            ColumnLayout {
                id: dialogCol

                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: 24
                }
                spacing: 16

                // Top header: DotMark + tracked label + circular close button
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    DotMark {
                        Layout.alignment: Qt.AlignVCenter
                        dotColor: contentRoot.theme.fg
                        centerColor: contentRoot.theme.accent
                    }

                    GlyphLabel {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        elide: Text.ElideRight
                        text: contentRoot.tr("permission request")
                        px: 11
                        color: contentRoot.theme.grey
                    }

                    Rectangle {
                        id: closeBtn

                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: 30
                        implicitHeight: 30
                        radius: 15
                        color: closeMa.pressed
                            ? contentRoot.theme.danger
                            : (closeMa.containsMouse ? contentRoot.theme.fg : contentRoot.theme.s2)
                        border {
                            width: 1
                            color: closeMa.pressed
                                ? contentRoot.theme.danger
                                : (closeMa.containsMouse ? contentRoot.theme.fg : contentRoot.theme.s3)
                        }

                        Text {
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: "×"
                            color: closeMa.pressed
                                ? "#ffffff"
                                : (closeMa.containsMouse ? contentRoot.theme.ink : contentRoot.theme.fg)
                            font {
                                family: contentRoot.theme.fonts.mono
                                pixelSize: 15
                            }
                        }

                        MouseArea {
                            id: closeMa

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: contentRoot.clearAndCancel()
                        }
                    }
                }

                // Identity ring + title + plain-text polkit message
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14

                    Item {
                        Layout.alignment: Qt.AlignTop
                        implicitWidth: 56
                        implicitHeight: 56

                        GlyphRing {
                            anchors.fill: parent
                            count: 24
                            dotSize: 3
                            value: contentRoot.hasError
                                ? 1.0
                                : (inputField.text.length > 0 ? Math.min(1.0, 0.25 + inputField.text.length * 0.08) : 1.0)
                            onColor: contentRoot.hasError ? contentRoot.theme.danger : contentRoot.theme.fg
                            offColor: contentRoot.theme.s3
                        }

                        GlyphAppIcon {
                            anchors.centerIn: parent
                            visible: contentRoot.iconName !== ""
                            services: contentRoot.services
                            iconName: contentRoot.iconName
                            plateColor: contentRoot.theme.s2
                            borderColor: contentRoot.theme.s3
                            badgeSize: 34
                        }

                        GlyphDotAvatar {
                            anchors {
                                fill: parent
                                margins: 11
                            }
                            visible: contentRoot.iconName === ""
                            fgColor: contentRoot.theme.fg
                            dimColor: contentRoot.theme.s3
                            accentColor: contentRoot.theme.accent
                            initial: "A"
                            activeAccent: contentRoot.hasError
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            text: (contentRoot.says !== "" ? String(contentRoot.ask?.ours?.name ?? "") : "") || contentRoot.tr("Authentication Required")
                            color: contentRoot.theme.fg
                            font {
                                family: contentRoot.theme.fonts.ui
                                pixelSize: 17
                                weight: Font.Medium
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            text: contentRoot.says !== "" ? contentRoot.says : contentRoot.rawMessage !== ""
                                ? contentRoot.rawMessage
                                : contentRoot.tr("Administrator privileges are required to perform this action.")
                            color: contentRoot.theme.grey
                            font {
                                family: contentRoot.theme.fonts.ui
                                pixelSize: 13
                            }
                            lineHeight: 1.35
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: contentRoot.detailsShown && contentRoot.command !== ""
                            textFormat: Text.PlainText
                            wrapMode: Text.WrapAnywhere
                            maximumLineCount: 12
                            elide: Text.ElideRight
                            text: contentRoot.command
                            color: contentRoot.theme.grey
                            font {
                                family: contentRoot.theme.fonts.mono
                                pixelSize: 11
                            }
                        }

                        GlyphLabel {
                            visible: contentRoot.command !== ""
                            text: contentRoot.detailsShown ? contentRoot.tr("Hide details") : contentRoot.tr("Show more details")
                            px: 10
                            color: detailsMa.containsMouse ? contentRoot.theme.fg : contentRoot.theme.grey

                            MouseArea {
                                id: detailsMa

                                anchors.fill: parent
                                anchors.margins: -6
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: contentRoot.detailsShown = !contentRoot.detailsShown
                            }
                        }
                    }
                }

                // Pill password field with sensitive-data hints and hold-to-reveal toggle
                Rectangle {
                    id: inputPill

                    Layout.fillWidth: true
                    implicitHeight: 46
                    radius: 23
                    color: contentRoot.theme.s2
                    border {
                        width: inputField.activeFocus || contentRoot.hasError ? 2 : 1
                        color: contentRoot.hasError
                            ? contentRoot.theme.danger
                            : (inputField.activeFocus ? contentRoot.theme.fg : contentRoot.theme.s3)
                    }

                    RowLayout {
                        anchors {
                            fill: parent
                            leftMargin: 16
                            rightMargin: 8
                        }
                        spacing: 8

                        TextInput {
                            id: inputField

                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            verticalAlignment: TextInput.AlignVCenter
                            focus: contentRoot.showDialogHere
                            clip: true
                            color: contentRoot.theme.fg
                            selectionColor: contentRoot.theme.fade(contentRoot.theme.fg, 0.25)
                            selectedTextColor: contentRoot.theme.fg
                            echoMode: (contentRoot.responseVisible || revealMa.pressed)
                                ? TextInput.Normal
                                : TextInput.Password
                            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                            font {
                                family: contentRoot.theme.fonts.mono
                                pixelSize: 14
                            }

                            KeyNavigation.tab: confirmBtn.enabled ? confirmBtn : cancelBtn
                            onAccepted: contentRoot.submitResponse()
                            Keys.onEscapePressed: contentRoot.clearAndCancel()

                            Text {
                                anchors {
                                    left: parent.left
                                    right: parent.right
                                    verticalCenter: parent.verticalCenter
                                }
                                visible: inputField.text.length === 0
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                text: contentRoot.rawPrompt !== ""
                                    ? contentRoot.rawPrompt
                                    : contentRoot.tr("Enter password")
                                color: contentRoot.theme.grey
                                font {
                                    family: contentRoot.theme.fonts.mono
                                    pixelSize: 13
                                }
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

                        // Hold-to-reveal monospace chip (only when response is hidden and non-empty)
                        Rectangle {
                            visible: !contentRoot.responseVisible && inputField.text.length > 0
                            Layout.alignment: Qt.AlignVCenter
                            radius: 12
                            color: revealMa.pressed ? contentRoot.theme.fg : contentRoot.theme.s1
                            border {
                                width: 1
                                color: contentRoot.theme.s3
                            }
                            implicitWidth: revealLbl.implicitWidth + 14
                            implicitHeight: 24

                            GlyphLabel {
                                id: revealLbl

                                anchors.centerIn: parent
                                text: revealMa.pressed ? contentRoot.tr("hide") : contentRoot.tr("show")
                                px: 9
                                color: revealMa.pressed ? contentRoot.theme.ink : contentRoot.theme.fg
                            }

                            MouseArea {
                                id: revealMa

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                            }
                        }
                    }
                }

                // Plain-text error feedback in Nothing red
                Text {
                    visible: contentRoot.hasError
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    text: contentRoot.errorText
                    color: contentRoot.theme.danger
                    font {
                        family: contentRoot.theme.fonts.mono
                        pixelSize: 11
                    }
                }

                // Action pills: CONFIRM (inverted) and CANCEL (outlined)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    ActionPill {
                        id: confirmBtn

                        Layout.fillWidth: true
                        label: contentRoot.tr("confirm")
                        primary: true
                        enabled: contentRoot.canSubmit
                        KeyNavigation.tab: cancelBtn
                        onTriggered: contentRoot.submitResponse()
                    }

                    ActionPill {
                        id: cancelBtn

                        Layout.fillWidth: true
                        label: contentRoot.tr("cancel")
                        primary: false
                        KeyNavigation.tab: inputField
                        onTriggered: contentRoot.clearAndCancel()
                    }
                }
            }
        }
    }

    component ActionPill: FocusScope {
        id: pill

        required property string label
        property bool primary: false
        signal triggered()

        implicitHeight: 40
        activeFocusOnTab: true

        Keys.onReturnPressed: {
            if (pill.enabled)
                pill.triggered();
        }
        Keys.onEnterPressed: {
            if (pill.enabled)
                pill.triggered();
        }
        Keys.onSpacePressed: {
            if (pill.enabled)
                pill.triggered();
        }
        Keys.onEscapePressed: contentRoot.clearAndCancel()

        Rectangle {
            anchors.fill: parent
            radius: 20
            color: {
                if (!pill.enabled)
                    return contentRoot.theme.s2;
                if (pill.primary)
                    return pillMa.containsMouse ? contentRoot.theme.fade(contentRoot.theme.fg, 0.88) : contentRoot.theme.fg;
                return pillMa.containsMouse ? contentRoot.theme.s3 : contentRoot.theme.s2;
            }
            border {
                width: pill.activeFocus ? 2 : 1
                color: {
                    if (!pill.enabled)
                        return contentRoot.theme.s3;
                    if (pill.activeFocus)
                        return contentRoot.theme.accent;
                    return pill.primary ? contentRoot.theme.fg : contentRoot.theme.s3;
                }
            }

            GlyphLabel {
                anchors.centerIn: parent
                text: pill.label
                px: 11
                color: {
                    if (!pill.enabled)
                        return contentRoot.theme.mute;
                    return pill.primary ? contentRoot.theme.ink : contentRoot.theme.fg;
                }
            }

            MouseArea {
                id: pillMa

                anchors.fill: parent
                enabled: pill.enabled
                hoverEnabled: true
                cursorShape: pill.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: pill.triggered()
            }
        }
    }
}
