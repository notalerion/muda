// SPDX-License-Identifier: GPL-3.0-or-later
// From: os/installer/ui/Main.qml, moved as it was
import QtQuick

Column {
    id: list

    required property var app

    readonly property bool several: app.others.length > 1 || !app.other

    spacing: 12

    Choice {
        title: T.tr(list.several ? "Leave them as they are" : "Leave it as it is")
        text: list.several ? T.tr("Nothing on them is touched.") : T.tr("Disk 2, %1. Nothing on it is touched.", app.called(app.other))
        chosen: !app.second
        onPicked: {
            app.second = false;
            app.otherSerial = "";
        }
    }
    Repeater {
        model: list.several ? app.others : []

        DiskCard {
            app: list.app
            chosen: app.second && modelData.serial === app.otherId
            onPicked: {
                app.otherSerial = modelData.serial;
                app.second = true;
            }
        }
    }
    Choice {
        visible: !list.several || app.second
        title: T.tr("Use it for Muda")
        text: app.other?.empty ? T.tr("Disk 2 is empty. The places share its space.") : T.tr("Erases Disk 2.") + " " + app.content(app.other)
        chosen: app.second
        onPicked: app.second = true

        Column {
            y: 8
            width: parent.width
            visible: app.second

            Repeater {
                model: app.places.length

                Item {
                    id: line

                    required property int index
                    readonly property var modelData: app.places[index]

                    width: parent.width
                    height: 46

                    Words {
                        id: name

                        anchors.verticalCenter: parent.verticalCenter
                        text: T.tr(line.modelData.name)
                    }
                    Words {
                        anchors.left: name.right
                        anchors.leftMargin: 12
                        anchors.baseline: name.baseline
                        text: T.tr(line.modelData.text, app.pc?.swap ?? 16)
                        color: "#8f8f94"
                        font.pixelSize: 13
                    }
                    Pick {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        options: [T.tr("Disk %1", 1), T.tr("Disk %1", 2)]
                        at: line.modelData.on
                        onPicked: i => app.place(line.index, i)
                    }
                }
            }
        }
    }
}
