// SPDX-License-Identifier: GPL-3.0-or-later
// From: slots/{cast,project}/windows, which each had their own
// The card of a panel about screens: its title, what stands in it, and below the way to the page of Settings.
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root

    required property string title
    property bool leadsOn: true
    default property alias rows: column.data
    property alias foot: footer.data

    signal settingsAsked()

    implicitWidth: 360
    implicitHeight: column.implicitHeight + 73
    width: implicitWidth
    height: implicitHeight
    color: Looks.colors.bgPanelBody
    focus: true
    Component.onCompleted: root.forceActiveFocus()

    ColumnLayout {
        id: column

        x: 12
        y: 12
        width: parent.width - 24
        spacing: 4

        WText {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Layout.bottomMargin: 8
            wrapMode: Text.Wrap
            text: root.title
            font.pixelSize: Looks.font.pixelSize.large
        }
    }

    Rectangle {
        id: footer

        anchors.bottom: parent.bottom
        width: parent.width
        height: 48
        color: Looks.colors.bgPanelFooter

        WBorderlessButton {
            x: 8
            visible: root.leadsOn
            anchors.verticalCenter: parent.verticalCenter
            implicitHeight: 32
            implicitWidth: more.implicitWidth + 24
            focusPolicy: Qt.NoFocus
            onClicked: root.settingsAsked()

            contentItem: WText {
                id: more

                horizontalAlignment: Text.AlignHCenter
                text: Looks.tr("More display settings")
            }
        }
    }
}
