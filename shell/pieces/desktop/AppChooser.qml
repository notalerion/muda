// SPDX-License-Identifier: GPL-3.0-or-later
// Open with > Choose another app: the fitting applications first, then all others.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls

Question {
    id: root

    required property string path
    property int chosen: 0
    readonly property var answer: root.services?.files?.openWith ?? ({})
    readonly property bool ready: root.answer.path === root.path
    readonly property var suggested: root.ready ? (root.answer.apps ?? []) : []
    readonly property var apps: root.ready ? root.suggested.concat(root.answer.others ?? []) : []
    readonly property string ending: (/[^/]\.([^./]+)$/.exec(root.path) ?? ["", ""])[1]

    signal done()

    function launch(always: bool): void {
        const app = root.apps[root.chosen];
        if (app)
            root.services?.files?.openWithApp(root.path, app.id, always);
        root.done();
    }

    dialogWidth: 400
    title: root.ending !== "" ? root.tr("Select an app to open this .%1 file").arg(root.ending) : root.tr("Select an app to open this file")
    onDismissed: root.done()
    Component.onCompleted: root.services?.files?.loadOpenWith(root.path)
    actions: [
        { label: root.tr("Always"), enabled: root.apps.length > 0, run: () => root.launch(true) },
        { label: root.tr("Just once"), primary: true, enabled: root.apps.length > 0, run: () => root.launch(false) }
    ]

    ListView {
        id: list

        width: parent.width
        height: Math.min(440, root.height - 260)
        clip: true
        focus: true
        model: root.apps
        currentIndex: root.chosen
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {
            id: bar

            contentItem: Rectangle {
                implicitWidth: bar.active ? 4 : 2
                radius: 2
                color: root.skin.soft
                opacity: bar.active && bar.size < 1 ? 0.5 : 0
            }
        }
        Keys.onUpPressed: root.chosen = Math.max(0, root.chosen - 1)
        Keys.onDownPressed: root.chosen = Math.min(root.apps.length - 1, root.chosen + 1)
        Keys.onReturnPressed: root.launch(false)
        Component.onCompleted: forceActiveFocus()

        delegate: Item {
            id: row

            required property var modelData
            required property int index
            readonly property string heading: row.index === 0 && root.suggested.length > 0 ? root.tr("Suggested apps")
                : (row.index === root.suggested.length ? root.tr("More options") : "")

            width: list.width
            height: plate.height + (row.heading !== "" ? 32 : 0)

            Text {
                visible: row.heading !== ""
                x: 4
                y: 8
                text: row.heading
                textFormat: Text.PlainText
                font.family: root.skin.font
                font.pixelSize: 14
                font.weight: Font.DemiBold
                color: root.skin.fg
            }

            Rectangle {
                id: plate

                anchors.bottom: parent.bottom
                width: parent.width - 12
                height: 48
                radius: root.skin.plateRadius
                color: root.chosen === row.index ? root.skin.chosen
                    : (mouse.containsMouse ? root.skin.plate : "transparent")

                Rectangle {
                    visible: root.chosen === row.index
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    height: 16
                    radius: 1.5
                    color: root.skin.accent
                }

                Image {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 32
                    height: 32
                    sourceSize: Qt.size(64, 64)
                    source: String(root.services?.apps?.iconFor(row.modelData.icon || row.modelData.id) ?? "")
                    asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
                    fillMode: Image.PreserveAspectFit
                }

                Text {
                    x: 56
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 64
                    text: row.modelData.name
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.family: root.skin.font
                    font.pixelSize: 14
                    color: root.skin.fg
                }

                MouseArea {
                    id: mouse

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: root.chosen = row.index
                    onDoubleClicked: root.launch(false)
                }
            }
        }
    }
}
