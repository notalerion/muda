// Adapted from end-4/dots-hyprland (modules/waffle/sessionScreen/SessionScreenContent.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import "../../../styles/windows"

FocusScope {
    id: contentRoot

    required property var services
    signal closeRequested()

    property int selectedIndex: 0

    focus: true

    // Top to bottom, only what is offered; the last one is the power button
    readonly property var buttons: [lockButton, switchButton, signOutButton, passwordButton, taskManagerButton, cancelButton, powerButton].filter(b => b !== switchButton || contentRoot.services.session.canSwitchUser)
    readonly property var selected: contentRoot.buttons[contentRoot.selectedIndex] ?? null

    function moveFocus(delta: int): void {
        contentRoot.selectedIndex = (contentRoot.selectedIndex + delta + contentRoot.buttons.length) % contentRoot.buttons.length;
    }

    function activateSelected(): void {
        contentRoot.selected?.clicked();
    }

    Component.onCompleted: {
        contentRoot.selectedIndex = 0;
        contentRoot.forceActiveFocus();
    }

    onVisibleChanged: {
        if (contentRoot.visible) {
            contentRoot.selectedIndex = 0;
            contentRoot.forceActiveFocus();
        }
    }

    Connections {
        target: contentRoot.Window.window

        function onActiveChanged(): void {
            if (contentRoot.Window.active && contentRoot.visible)
                contentRoot.forceActiveFocus();
        }
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            contentRoot.closeRequested();
            event.accepted = true;
        } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
            contentRoot.moveFocus(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) {
            contentRoot.moveFocus(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            if (!event.isAutoRepeat)
                contentRoot.activateSelected();
            event.accepted = true;
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: contentRoot.closeRequested()
    }

    ColumnLayout {
        id: actionColumn

        anchors.centerIn: parent
        width: Math.min(240, contentRoot.width - 48)
        spacing: 4

        SessionOptionButton {
            id: lockButton

            Layout.fillWidth: true
            focused: contentRoot.selected === lockButton
            labelText: contentRoot.services.i18n.tr("Lock")
            onClicked: {
                contentRoot.closeRequested();
                contentRoot.services.session.lock();
            }
        }

        SessionOptionButton {
            id: switchButton

            Layout.fillWidth: true
            visible: contentRoot.services.session.canSwitchUser
            focused: contentRoot.selected === switchButton
            labelText: contentRoot.services.i18n.tr("Switch user")
            onClicked: {
                contentRoot.closeRequested();
                contentRoot.services.session.switchUser();
            }
        }

        SessionOptionButton {
            id: signOutButton

            Layout.fillWidth: true
            focused: contentRoot.selected === signOutButton
            labelText: contentRoot.services.i18n.tr("Sign out")
            onClicked: {
                contentRoot.closeRequested();
                contentRoot.services.session.logout();
            }
        }

        SessionOptionButton {
            id: passwordButton

            Layout.fillWidth: true
            focused: contentRoot.selected === passwordButton
            labelText: contentRoot.services.i18n.tr("Change a password")
            onClicked: {
                contentRoot.closeRequested();
                contentRoot.services.session.changePassword();
            }
        }

        SessionOptionButton {
            id: taskManagerButton

            Layout.fillWidth: true
            focused: contentRoot.selected === taskManagerButton
            labelText: contentRoot.services.i18n.tr("Task Manager")
            onClicked: {
                contentRoot.closeRequested();
                contentRoot.services.session.execApp("taskManager");
            }
        }

        CancelButton {
            id: cancelButton

            Layout.fillWidth: true
            Layout.topMargin: 36
            focused: contentRoot.selected === cancelButton
            labelText: contentRoot.services.i18n.tr("Cancel")
            onClicked: contentRoot.closeRequested()
        }
    }

    RowLayout {
        anchors {
            bottom: parent.bottom
            right: parent.right
            bottomMargin: 24
            rightMargin: 32
        }
        spacing: 8

        Item {
            implicitWidth: 40
            implicitHeight: 40

            FluentIcon {
                anchors.centerIn: parent
                icon: "wifi-1"
                color: Looks.darkColors.inactiveIcon
                implicitSize: 20

                FluentIcon {
                    anchors.fill: parent
                    icon: WIcons.internetIcon
                    color: Looks.darkColors.fg
                }
            }
        }

        PowerButton {
            id: powerButton

            services: contentRoot.services
            focusRingShown: contentRoot.selected === powerButton
        }
    }

    component SessionOptionButton: AbstractButton {
        id: optBtn

        required property string labelText
        property bool focused: false

        implicitHeight: 40
        hoverEnabled: true

        background: Rectangle {
            radius: Looks.radius.medium
            color: optBtn.down
                ? "#10FFFFFF"
                : optBtn.hovered
                    ? "#1AFFFFFF"
                    : "transparent"

            Rectangle {
                visible: optBtn.focused || optBtn.activeFocus
                anchors {
                    fill: parent
                    margins: -2
                }
                radius: Looks.radius.medium + 2
                color: "transparent"
                border.width: 2
                border.color: "#FFFFFF"
            }
        }

        contentItem: WText {
            leftPadding: 12
            rightPadding: 12
            verticalAlignment: Text.AlignVCenter
            horizontalAlignment: Text.AlignLeft
            text: optBtn.labelText
            font.pixelSize: 14
            font.weight: Looks.font.weight.regular
            color: optBtn.down ? Looks.darkColors.fg1 : Looks.darkColors.fg
        }
    }

    component CancelButton: AbstractButton {
        id: cancelBtn

        required property string labelText
        property bool focused: false

        implicitHeight: 32
        hoverEnabled: true

        background: Rectangle {
            radius: Looks.radius.medium
            color: cancelBtn.down
                ? Looks.tinted("#242424")
                : cancelBtn.hovered
                    ? Looks.tinted("#383838")
                    : Looks.tinted("#2C2C2C")
            border.width: 1
            border.color: Looks.tinted("#454545")

            Rectangle {
                visible: cancelBtn.focused || cancelBtn.activeFocus
                anchors {
                    fill: parent
                    margins: -3
                }
                radius: Looks.radius.medium + 3
                color: "transparent"
                border.width: 2
                border.color: "#FFFFFF"
            }
        }

        contentItem: WText {
            text: cancelBtn.labelText
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: 14
            font.weight: Looks.font.weight.regular
            color: Looks.darkColors.fg
        }
    }
}
