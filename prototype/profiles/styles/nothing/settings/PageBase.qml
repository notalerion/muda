// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property var control: null
    property var kit: null
    property var tokens: ({})

    readonly property color fgColor: root.kit?.fg ?? "#f2f2f2"
    readonly property color subfgColor: root.kit?.subfg ?? "#8c8c8c"
    readonly property color hoverColor: root.kit?.navHover ?? "#141414"
    readonly property color borderColor: root.kit?.cardBorderColor ?? "#262626"
    readonly property color dividerColor: root.kit?.dividerColor ?? "#1f1f1f"
    readonly property color accentColor: root.kit?.accent ?? "#d71921"
    readonly property string dotFont: root.kit?.dotFont ?? "Doto"
    readonly property bool isSubPage: Boolean(root.control?.isSubPage ?? false)
    readonly property string pageTitle: String(root.kit?.table?.pageTitle(root.control?.nState?.currentPageIdx ?? -1) || root.control?.title || "")

    implicitWidth: headerCol.implicitWidth
    implicitHeight: Math.max(48, headerCol.implicitHeight + 10)

    ColumnLayout {
        id: headerCol

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Rectangle {
                visible: root.isSubPage
                implicitWidth: 34
                implicitHeight: 34
                radius: 17
                color: backArea.containsMouse ? root.hoverColor : "transparent"
                border.width: 1
                border.color: root.borderColor

                SettingsIcon {
                    anchors.centerIn: parent
                    name: "arrow_back"
                    size: 14
                    color: root.fgColor
                    accentColor: root.accentColor
                }

                MouseArea {
                    id: backArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.control?.nState && typeof root.control.nState.closeSubPage === "function")
                            root.control.nState.closeSubPage();
                    }
                }
            }

            // Dot-matrix uppercase page heading (Doto)
            Text {
                Layout.fillWidth: true
                text: root.pageTitle
                textFormat: Text.PlainText
                color: root.fgColor
                font {
                    family: root.dotFont
                    pixelSize: 28
                    weight: Font.Black
                    capitalization: Font.AllUppercase
                    letterSpacing: 1.0
                    variableAxes: ({ "ROND": 100, "wght": 900 })
                }
                elide: Text.ElideRight
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: root.dividerColor
        }
    }
}
