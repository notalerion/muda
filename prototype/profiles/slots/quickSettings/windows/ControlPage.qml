// Adapted from end-4/dots-hyprland (waffle/actionCenter/volumeControl/VolumeControl.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

Item {
    id: root

    required property string title
    required property string settingsText
    required property string settingsPage
    property bool busy: false
    property bool fills: true
    readonly property var services: Looks.services

    default property alias body: column.data
    property alias corner: head.data
    property alias foot: footer.data

    signal backRequested()
    signal settingsRequested(page: string)

    function tr(text: string): string {
        return root.services?.i18n?.tr(text) ?? text;
    }

    WPanelPageColumn {
        anchors.fill: parent

        BodyRectangle {
            ColumnLayout {
                id: column

                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    bottom: root.fills ? parent.bottom : undefined
                    margins: 4
                }
                spacing: 4

                ColumnLayout {
                    implicitHeight: head.implicitHeight
                    Layout.fillWidth: true
                    spacing: 0

                    RowLayout {
                        id: head

                        Layout.fillWidth: true
                        spacing: 0

                        HeaderRow {
                            Layout.fillWidth: true
                            title: root.title
                            onBackRequested: root.backRequested()
                        }
                    }

                    FadeLoader {
                        Layout.leftMargin: -4
                        Layout.rightMargin: -4
                        Layout.fillWidth: true
                        shown: root.busy
                        visible: true
                        sourceComponent: WIndeterminateProgressBar {}
                    }
                }
            }
        }

        WPanelSeparator {}

        FooterRectangle {
            id: footer

            WTextButton {
                anchors {
                    verticalCenter: parent.verticalCenter
                    left: parent.left
                }
                text: root.settingsText
                onClicked: root.settingsRequested(root.settingsPage)
            }
        }
    }
}
