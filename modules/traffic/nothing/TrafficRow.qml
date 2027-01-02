pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "kit" as Kit
import "parts" as Parts
import "parts/parts" as Dots

Parts.Fold {
    id: root

    readonly property bool isApp: ident.startsWith("app:")
    readonly property var item: model.itemOf(ident)
    readonly property bool alert: item !== null && model.isAlertCategory(item.category)
    readonly property bool warn: item !== null && model.isWarnCategory(item.category)
    readonly property var appConns: isApp ? model.connectionsOfApp(ident) : []

    lineHeight: 56
    indent: 42
    more: item ? details : null

    Rectangle {
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        width: 8
        height: 8
        radius: 4
        color: root.alert ? root.ui.red : root.item?.active ? root.ui.text : "transparent"
        border.width: root.alert || root.item?.active ? 0 : 1
        border.color: root.ui.dim
    }

    Kit.ProgramPicture {
        visible: root.wide
        x: 30
        anchors.verticalCenter: parent.verticalCenter
        width: 18
        height: 18
        grey: true
        opacity: root.item?.active ? 0.9 : 0.5
        source: root.item ? root.model.pictureOf(root.item) : ""
    }

    Column {
        x: root.wide ? 58 : 34
        width: Math.max(80, rightRow.x - x - 14)
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Dots.Words {
            width: parent.width
            ui: root.ui
            size: 14
            text: !root.item ? "" : root.isApp ? root.item.name : root.item.destination
        }

        Dots.Words {
            width: parent.width
            ui: root.ui
            size: 11
            color: root.ui.dim
            text: !root.item ? "" : root.isApp ? root.item.headline : `${root.item.appName} · ${root.item.remoteIp}:${root.item.remotePort} · ${root.item.networkType}`
        }
    }

    Row {
        id: rightRow

        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12

        Rectangle {
            visible: root.item !== null && (root.alert || root.warn || root.wide)
            anchors.verticalCenter: parent.verticalCenter
            height: 22
            width: tagText.implicitWidth + 16
            radius: 11
            color: root.alert ? root.ui.red : "transparent"
            border.width: root.alert ? 0 : 1
            border.color: root.ui.line

            Dots.Words {
                id: tagText

                anchors.centerIn: parent
                ui: root.ui
                size: 10
                mono: true
                font.capitalization: Font.AllUppercase
                font.letterSpacing: 0.6
                color: root.alert ? "#ffffff" : root.warn ? root.ui.text : root.ui.dim
                text: root.item ? root.model.categoryLabel(root.item.category) : ""
            }
        }

        Dots.Words {
            anchors.verticalCenter: parent.verticalCenter
            width: 72
            horizontalAlignment: Text.AlignRight
            ui: root.ui
            size: 12
            mono: true
            color: root.item?.active ? root.ui.text : root.ui.dim
            text: !root.item ? "" : root.isApp ? `${root.item.activeConnections}/${root.item.totalConnections}` : root.item.proto
        }
    }

    Component {
        id: details

        Column {
            spacing: 14

            Rectangle {
                width: parent.width
                height: explainWords.height + 16
                radius: 10
                color: "transparent"
                border.width: 1
                border.color: root.alert ? root.ui.red : root.ui.line

                Dots.Words {
                    id: explainWords

                    x: 12
                    y: 8
                    width: parent.width - 24
                    ui: root.ui
                    size: 12
                    wrapMode: Text.Wrap
                    color: root.alert ? root.ui.text : root.ui.soft
                    text: root.item?.explanation ?? ""
                }
            }

            Parts.Facts {
                width: parent.width
                ui: root.ui
                facts: root.model.factsOf(root.ident)
            }

            Flow {
                visible: root.isApp && root.appConns.length > 0
                width: parent.width
                spacing: 8

                Repeater {
                    model: ScriptModel {
                        values: root.appConns.map(c => c.id)
                    }

                    Dots.Key {
                        required property string modelData
                        readonly property var conn: root.model.connById[modelData] ?? null

                        ui: root.ui
                        alarm: conn !== null && root.model.isAlertCategory(conn.category)
                        text: conn ? `${conn.destination} · ${conn.proto}` : ""
                        onClicked: root.ui.jumpToConnection(modelData)
                    }
                }
            }

            Flow {
                width: parent.width
                spacing: 8

                Dots.Key {
                    ui: root.ui
                    current: true
                    text: root.model.tr("Copy details")
                    onClicked: root.model.copyDetails(root.ident)
                }

                Dots.Key {
                    ui: root.ui
                    text: root.isApp ? root.model.tr("Copy destinations") : root.model.tr("Copy address")
                    onClicked: root.model.copyDestination(root.ident)
                }

                Dots.Key {
                    visible: Boolean(root.item?.exe)
                    ui: root.ui
                    text: root.model.tr("Copy path")
                    onClicked: root.model.copyPath(root.ident)
                }

                Dots.Key {
                    visible: !root.isApp && Boolean(root.item?.appKey)
                    ui: root.ui
                    text: root.item ? root.model.tr("Program: %1").arg(root.item.appName) : ""
                    onClicked: root.ui.jumpToApp(root.item.appKey)
                }
            }
        }
    }
}
