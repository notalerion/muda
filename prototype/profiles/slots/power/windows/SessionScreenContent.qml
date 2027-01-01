// Adapted from end-4/dots-hyprland (modules/waffle/sessionScreen/SessionScreenContent.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.pieces
import "../../../styles/windows"

PowerContent {
    id: contentRoot

    motion: way
    choices: [
        ...contentRoot.services.session.offers(["lock", "switchUser", "logout", "password", "taskManager"]),
        { id: "cancel", text: contentRoot.services.i18n.tr("Cancel"), run: () => {} },
        { id: "power", text: "", stays: true, run: () => powerButton.clicked() }
    ]

    AtOnce {
        id: way
    }

    Rectangle {
        anchors.fill: parent
        color: "#000000"
    }

    ColumnLayout {
        id: actionColumn

        anchors.centerIn: parent
        width: Math.min(240, contentRoot.width - 48)
        spacing: 4

        Repeater {
            model: contentRoot.choices.slice(0, -2)

            SessionOptionButton {
                required property var modelData
                required property int index

                Layout.fillWidth: true
                focused: contentRoot.index === index
                labelText: modelData.text
                onClicked: contentRoot.take(modelData)
            }
        }

        CancelButton {
            Layout.fillWidth: true
            Layout.topMargin: 36
            focused: contentRoot.chosen?.id === "cancel"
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
            focusRingShown: contentRoot.chosen?.id === "power"
            onChosen: contentRoot.closeRequested()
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
            font.pixelSize: Looks.text(14)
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
            font.pixelSize: Looks.text(14)
            font.weight: Looks.font.weight.regular
            color: Looks.darkColors.fg
        }
    }
}
