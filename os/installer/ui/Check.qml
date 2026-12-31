// New: the list idea of dxdiag and hw-probe; built of the pieces of the installer (Words, Small), no page of upstream/ lists parts with a state
import QtQuick

Rectangle {
    id: root

    property var told: null
    property var sticks: []
    property string said
    property bool busy
    property bool asked
    readonly property var lines: root.told?.lines ?? []
    readonly property var groups: [
        { state: "fault", title: "Does not work" },
        { state: "unknown", title: "Try it yourself" },
        { state: "works", title: "Works" },
        { state: "fact", title: "About this computer" }
    ].map(g => Object.assign({}, g, { lines: root.lines.filter(l => l.state === g.state) })).filter(g => g.lines.length)

    signal look
    signal findSticks
    signal sound
    signal heard(yes: bool)
    signal save(where: string)
    signal send
    signal leave

    function played(told: var): void {
        root.said = told.ok ? "" : T.tr(told.error);
        root.asked = told.ok;
    }

    color: "#1c1c1d"
    focus: true
    Keys.onEscapePressed: hand.asking ? hand.asking = "" : root.leave()
    Keys.onUpPressed: list.flick(0, 900)
    Keys.onDownPressed: list.flick(0, -900)

    Column {
        id: head

        x: 40
        y: 32
        width: root.width - 80
        spacing: 6

        Words {
            text: T.tr("Test this computer")
            font.pixelSize: 28
            font.weight: 600
        }
        Words {
            width: parent.width
            text: !root.told ? T.tr("Looking at the parts of this computer…") : !root.told.ok ? T.tr(root.told.error) : T.tr("Nothing was changed. Without names, addresses or serial numbers.")
            color: "#a5a5aa"
        }
    }
    Flickable {
        id: list

        anchors.top: head.bottom
        anchors.topMargin: 20
        anchors.bottom: foot.top
        anchors.bottomMargin: 16
        x: 40
        width: root.width - 80
        contentHeight: all.height
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: all

            width: parent.width - 14
            spacing: 22

            Repeater {
                model: root.groups

                Column {
                    id: group

                    required property var modelData

                    width: all.width
                    spacing: 6

                    Words {
                        text: T.tr(group.modelData.title)
                        font.pixelSize: 17
                        font.weight: Font.Medium
                    }
                    Repeater {
                        model: group.modelData.lines

                        Rectangle {
                            id: line

                            required property var modelData

                            width: group.width
                            height: words.height + 20
                            radius: 8
                            color: modelData.state === "fault" ? "#1fffffff" : "#0affffff"
                            border.color: modelData.state === "fault" ? "#d9ffffff" : "#1cffffff"

                            Words {
                                x: 14
                                y: 10
                                width: 160
                                text: T.tr(line.modelData.part)
                                font.pixelSize: 14
                            }
                            Column {
                                id: words

                                x: 184
                                y: 10
                                width: parent.width - 198

                                Words {
                                    visible: text !== ""
                                    width: parent.width
                                    text: line.modelData.name
                                    font.pixelSize: 14
                                    wrapMode: Text.Wrap
                                }
                                Words {
                                    width: parent.width
                                    text: line.modelData.text
                                    color: "#b9b9bc"
                                    font.pixelSize: 14
                                    wrapMode: Text.Wrap
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    Rectangle {
        anchors.right: list.right
        y: list.y + list.visibleArea.yPosition * list.height
        width: 4
        height: list.visibleArea.heightRatio * list.height
        visible: list.contentHeight > list.height
        radius: 2
        color: "#59ffffff"
    }
    Column {
        id: foot

        x: 40
        width: root.width - 80
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 24
        spacing: 12

        Words {
            width: parent.width
            visible: root.asked
            text: T.tr("Two tones, left and then right. Did you hear them?")
        }
        Row {
            visible: root.asked
            spacing: 10

            Small { text: T.tr("Yes"); onClicked: { root.asked = false; root.heard(true); } }
            Small { text: T.tr("No"); onClicked: { root.asked = false; root.heard(false); } }
        }
        HandOut {
            id: hand

            width: parent.width
            wait: root.busy || !root.told?.ok ? T.tr("One moment") : ""
            warning: T.tr("The list above goes to a public box on the internet that forgets it after some hours. Nothing else is sent.")
            said: root.said
            sticks: root.sticks
            onAskingChanged: if (hand.asking) root.asked = false
            onFindSticks: root.findSticks()
            onSave: where => root.save(where)
            onSend: root.send()

            Small { text: T.tr("Test sound"); why: hand.wait; onClicked: { hand.asking = ""; root.asked = false; root.said = T.tr("Listen…"); root.sound(); } }
            Small { text: T.tr("Look again"); why: root.told && !root.busy ? "" : T.tr("One moment"); onClicked: { hand.asking = ""; root.asked = false; root.said = ""; root.look(); } }
            Small { text: T.tr("Close"); onClicked: root.leave() }
        }
    }
}
