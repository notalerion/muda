pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import "kit" as Kit
import "parts" as Parts

Rectangle {
    id: root

    property var ui: null
    property bool closable: false
    readonly property var model: ui.model
    readonly property string chosen: ui.chosen
    readonly property var item: model.itemOf(chosen)
    readonly property bool isApp: chosen.startsWith("app:")
    readonly property var facts: model.factsOf(chosen)
    readonly property var appConns: isApp ? model.connectionsOfApp(chosen) : []
    readonly property bool alert: item !== null && model.isAlertCategory(item.category)
    readonly property bool warn: item !== null && model.isWarnCategory(item.category)
    signal closed

    color: ui.content
    Accessible.role: Accessible.Pane
    Accessible.name: (isApp ? item?.name : item?.destination) ?? ""

    Rectangle {
        width: 1
        height: parent.height
        color: root.ui.line
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onWheel: wheel => wheel.accepted = true
    }

    Flickable {
        id: flick

        anchors.fill: parent
        anchors.leftMargin: 1
        contentHeight: column.height + 32
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: Kit.Bar {
            ui: root.ui
        }

        Column {
            id: column

            x: 18
            y: 16
            width: flick.width - 36
            spacing: 10

            Item {
                width: parent.width
                height: Math.max(40, headCol.height)

                Kit.ProgramPicture {
                    y: 4
                    width: 32
                    height: 32
                    source: root.item ? root.model.pictureOf(root.item) : ""
                }

                Column {
                    id: headCol

                    x: 44
                    width: parent.width - x - (closer.visible ? 36 : 0)
                    spacing: 2

                    Kit.Words {
                        width: parent.width
                        ui: root.ui
                        size: 16
                        strong: true
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        text: (root.isApp ? root.item?.name : root.item?.destination) ?? ""
                    }

                    Kit.Words {
                        width: parent.width
                        ui: root.ui
                        color: root.ui.dim
                        elide: Text.ElideMiddle
                        text: !root.item ? "" : root.isApp ? (root.item.exe || root.item.appId || "") : `${root.item.appName ?? ""} · ${root.item.proto ?? ""} ${root.item.remotePort ?? ""}`
                    }
                }

                Parts.PushButton {
                    id: closer

                    visible: root.closable
                    anchors.right: parent.right
                    anchors.rightMargin: -6
                    y: -4
                    ui: root.ui
                    flat: true
                    bare: true
                    glyph: "dismiss"
                    text: root.model.tr("Close details")
                    onClicked: root.closed()
                }
            }

            Row {
                visible: root.item !== null
                spacing: 6

                Rectangle {
                    height: 22
                    width: catWords.implicitWidth + 20
                    radius: 11
                    color: root.alert ? root.ui.badBack : root.warn ? root.ui.warnBack : root.ui.control
                    border.width: 1
                    border.color: root.alert ? Qt.alpha(root.ui.bad, 0.35) : root.warn ? Qt.alpha(root.ui.warn, 0.35) : root.ui.cardStroke

                    Kit.Words {
                        id: catWords

                        anchors.centerIn: parent
                        ui: root.ui
                        size: 11
                        strong: true
                        color: root.alert ? root.ui.bad : root.warn ? root.ui.warn : root.ui.text
                        text: root.item ? root.model.categoryLabel(root.item.category) : ""
                    }
                }

                Rectangle {
                    height: 22
                    width: liveWords.implicitWidth + 26
                    radius: 11
                    color: root.ui.control
                    border.width: 1
                    border.color: root.ui.cardStroke

                    Rectangle {
                        x: 9
                        anchors.verticalCenter: parent.verticalCenter
                        width: 6
                        height: 6
                        radius: 3
                        color: root.item?.active ? root.ui.good : root.ui.off
                    }

                    Kit.Words {
                        id: liveWords

                        x: 20
                        anchors.verticalCenter: parent.verticalCenter
                        ui: root.ui
                        size: 11
                        color: root.item?.active ? root.ui.text : root.ui.dim
                        text: root.item ? root.model.statusText(root.item) : ""
                    }
                }
            }

            Rectangle {
                visible: root.item !== null
                width: parent.width
                height: explainText.height + 22
                radius: 6
                color: root.alert ? root.ui.badBack : root.warn ? root.ui.warnBack : root.ui.card
                border.width: 1
                border.color: root.alert ? Qt.alpha(root.ui.bad, 0.35) : root.warn ? Qt.alpha(root.ui.warn, 0.35) : root.ui.cardStroke

                Parts.Glyph {
                    x: 12
                    y: 12
                    ui: root.ui
                    name: root.alert ? "failed" : root.warn ? "warning" : root.item?.category === "local" ? "computer" : "running"
                    color: root.alert ? root.ui.bad : root.warn ? root.ui.warn : root.item?.category === "local" ? root.ui.accentColor : root.ui.good
                }

                Kit.Words {
                    id: explainText

                    x: 38
                    y: 11
                    width: parent.width - 50
                    ui: root.ui
                    wrapMode: Text.Wrap
                    lineHeight: 1.25
                    text: root.item?.explanation ?? ""
                }
            }

            Flow {
                visible: root.item !== null
                width: parent.width
                spacing: 6

                Parts.PushButton {
                    ui: root.ui
                    accent: true
                    glyph: "copy"
                    text: root.model.tr("Copy details")
                    onClicked: root.model.copyDetails(root.chosen)
                }

                Parts.PushButton {
                    ui: root.ui
                    text: root.isApp ? root.model.tr("Copy destinations") : root.model.tr("Copy address")
                    onClicked: root.model.copyDestination(root.chosen)
                }

                Parts.PushButton {
                    visible: Boolean(root.item?.exe)
                    ui: root.ui
                    text: root.model.tr("Copy path")
                    onClicked: root.model.copyPath(root.chosen)
                }
            }

            Parts.CardButton {
                visible: !root.isApp && root.item !== null && Boolean(root.model.appById[root.item.appKey])
                width: parent.width
                height: 44
                ui: root.ui
                says: root.item ? root.model.tr("Show all connections of %1").arg(root.item.appName) : ""
                onClicked: root.model.inspectApp(root.item.appKey)

                Kit.ProgramPicture {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    source: root.item ? root.model.pictureOf(root.item) : ""
                }

                Kit.Words {
                    x: 38
                    width: parent.width - 66
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root.ui
                    strong: true
                    text: root.item ? root.model.tr("All traffic of %1").arg(root.item.appName) : ""
                }

                Parts.Glyph {
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root.ui
                    size: 11
                    name: "chevron-right"
                    color: root.ui.dim
                }
            }

            Kit.Words {
                topPadding: 4
                ui: root.ui
                size: 14
                strong: true
                text: root.model.tr("What this means")
                Accessible.role: Accessible.Heading
            }

            Repeater {
                model: root.facts.length

                Item {
                    id: factRow

                    required property int index
                    readonly property string label: root.facts[index]?.[0] ?? ""
                    readonly property string val: root.facts[index]?.[1] ?? ""

                    width: column.width
                    height: Math.max(20, valWords.height + 4)

                    Kit.Words {
                        width: 108
                        ui: root.ui
                        color: root.ui.dim
                        text: factRow.label
                    }

                    Kit.Words {
                        id: valWords

                        x: 114
                        width: parent.width - x
                        ui: root.ui
                        wrapMode: Text.Wrap
                        maximumLineCount: 4
                        color: factRow.label === root.model.tr("Why flagged") && root.alert ? root.ui.bad
                            : factRow.label === root.model.tr("Why flagged") && root.warn ? root.ui.warn
                            : root.ui.text
                        text: factRow.val
                    }
                }
            }

            Kit.Words {
                visible: root.isApp && root.appConns.length > 0
                topPadding: 6
                ui: root.ui
                size: 14
                strong: true
                text: root.model.tr("Destinations (%1)").arg(root.appConns.length)
                Accessible.role: Accessible.Heading
            }

            Repeater {
                model: ScriptModel {
                    values: root.appConns.map(c => c.id)
                }

                Parts.CardButton {
                    id: destCard

                    required property string modelData
                    readonly property var conn: root.model.connById[modelData] ?? null
                    readonly property bool cAlert: conn !== null && root.model.isAlertCategory(conn.category)
                    readonly property bool cWarn: conn !== null && root.model.isWarnCategory(conn.category)

                    width: column.width
                    height: 54
                    ui: root.ui
                    says: conn ? `${conn.destination}, ${conn.proto}, ${root.model.categoryLabel(conn.category)}` : ""
                    onClicked: root.model.inspectConnection(modelData)

                    Rectangle {
                        x: 12
                        anchors.verticalCenter: parent.verticalCenter
                        width: 7
                        height: 7
                        radius: 3.5
                        color: destCard.cAlert ? root.ui.bad : destCard.cWarn ? root.ui.warn : destCard.conn?.active ? root.ui.good : root.ui.off
                    }

                    Column {
                        x: 28
                        width: parent.width - x - 32
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Kit.Words {
                            width: parent.width
                            ui: root.ui
                            strong: true
                            elide: Text.ElideMiddle
                            text: destCard.conn?.destination ?? ""
                        }

                        Kit.Words {
                            width: parent.width
                            ui: root.ui
                            size: 11
                            color: destCard.cAlert ? root.ui.bad : destCard.cWarn ? root.ui.warn : root.ui.dim
                            text: destCard.conn ? `${destCard.conn.proto} :${destCard.conn.remotePort} · ${root.model.categoryLabel(destCard.conn.category)} · ${root.model.statusText(destCard.conn)}` : ""
                        }
                    }

                    Parts.Glyph {
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        ui: root.ui
                        size: 11
                        name: "chevron-right"
                        color: root.ui.dim
                    }
                }
            }
        }
    }
}
