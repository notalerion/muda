// SPDX-License-Identifier: GPL-3.0-or-later
// A classic dialog: tabs, the page of the open one, and OK, Cancel, Apply
// New: properties.qml and system.qml each had it
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../kit"

Frame {
    id: root

    // { id, text, page, given }: `page` is a file beside this one with `ui`, loaded when its tab is first opened
    property var tabs: []
    property string tab: ""
    property bool ready: true
    property bool dirty: false
    property bool busy: false
    property bool closing: false
    property var pictures: []
    default property alias over: over.data
    readonly property alias question: question
    readonly property string shown: tabs.some(t => t.id === tab) ? tab : tabs[0]?.id ?? ""
    readonly property var sheet: dark ? ({ page: "#2b2b2b", field: "#1f1f1f", line: "#3d3d3d", button: "#333333", buttonHover: "#3d3d3d", buttonPressed: "#2a2a2a", disabled: "#2a2a2a", edge: "#5a5a5a", edgeOff: "#3a3a3a", mark: "#9a9a9a", group: "#99ebff", chosen: "#3d4f5c", pointed: "#333c42", rest: "#5c5c5c" })
        : ({ page: "#ffffff", field: "#ffffff", line: "#dcdcdc", button: "#fdfdfd", buttonHover: "#e0eef9", buttonPressed: "#cce4f7", disabled: "#f5f5f5", edge: "#d0d0d0", edgeOff: "#e5e5e5", mark: "#868686", group: "#003399", chosen: "#cce8ff", pointed: "#e5f3ff", rest: "#e6e6e6" })

    signal write

    function save(close: bool): void {
        if (root.busy)
            return;
        root.closing = close;
        if (root.dirty)
            root.write();
        else if (close)
            Qt.quit();
    }

    function tell(title: string, body: string, then: var): void {
        question.ask({ title, body, answers: [[root.tr("OK"), then ?? null]] });
    }

    plainTitle: false
    titleItems: [
        Picture {
            visible: root.pictures.length > 0
            x: 10
            y: 8
            sourceSize: Qt.size(48, 48)
            mipmap: true
            names: root.pictures
        },
        Words {
            x: root.pictures.length > 0 ? 32 : 10
            width: parent.width - x - 4
            height: parent.height
            verticalAlignment: Text.AlignVCenter
            ui: root
            text: root.name
        }
    ]
    base: dark ? "#202020" : "#f0f0f0"
    captions: ["close"]
    minimumSize: Qt.size(implicitWidth, implicitHeight)
    maximumSize: minimumSize

    FocusScope {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Qt.quit()
        Keys.onReturnPressed: root.save(true)
        Keys.onPressed: event => page.turn(event)

        Tabs {
            id: page

            ui: root
        }

        Repeater {
            model: ScriptModel {
                values: root.ready ? root.tabs : []
                objectProp: "id"
            }

            Loader {
                required property var modelData
                readonly property bool open: root.shown === modelData.id

                function load(): void {
                    if (open && status === Loader.Null)
                        setSource(modelData.page, Object.assign({ ui: root }, modelData.given));
                }

                visible: open
                x: page.x + 12
                y: page.y + 12
                width: page.width - 24
                height: page.height - 24
                onOpenChanged: load()
                Component.onCompleted: load()
            }
        }

        Answers {
            ui: root
            busy: root.busy
        }

        Item {
            id: over

            anchors.fill: parent
        }

        Question {
            id: question

            ui: root
        }
    }
}
