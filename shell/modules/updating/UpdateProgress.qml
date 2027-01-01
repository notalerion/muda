// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.modules.look
import qs.utils

// How far it is, the parts of it, and at the end what to do next
Column {
    id: root

    required property var updates
    readonly property string state_: root.updates.run.state ?? ""
    readonly property bool failed: root.state_ === "failed"
    readonly property bool done: root.state_ === "done"
    readonly property bool needsRestart: root.done && (root.updates.restart.need === "restart" || root.updates.run.kind === "back" || root.updates.run.restart === true)
    // The point that was made before this run
    readonly property string point: String(root.updates.run.point ?? "")

    spacing: 16

    // Tab and the arrows go from button to button, Escape puts the window away. Enter only counts on a button:
    // nobody shall restart by a key that was meant for another window
    function move(event: var, forward: bool): void {
        event.accepted = true;
        (root.Window.activeFocusItem ?? root).nextItemInFocusChain(forward)?.forceActiveFocus(Qt.TabFocusReason);
    }
    function putAway(): void {
        if (root.failed)
            root.updates.dismiss();
        root.updates.showing = false;
    }

    focus: true
    Component.onCompleted: root.forceActiveFocus()
    Keys.onEscapePressed: root.putAway()
    Keys.onLeftPressed: event => root.move(event, false)
    Keys.onUpPressed: event => root.move(event, false)
    Keys.onRightPressed: event => root.move(event, true)
    Keys.onDownPressed: event => root.move(event, true)

    Item {
        width: parent.width
        height: Math.max(title.height, percent.height)

        LookText {
            id: title

            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - percent.width - 16
            font.family: Look.titleFont
            font.pixelSize: Look.nothing ? 28 : 24
            font.weight: Look.windows ? Font.DemiBold : Font.Medium
            text: root.failed ? Tr.tr("That did not work") : root.needsRestart ? Tr.tr("Restart to finish") : root.done ? Tr.tr("All done") : root.updates.headline
        }
        LookText {
            id: percent

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: root.updates.running
            font.family: Look.titleFont
            font.pixelSize: title.font.pixelSize
            text: `${Math.floor(root.updates.progress * 100)}%`
        }
    }

    // Dots in nothing, a thin line in windows, a thick one else
    Item {
        id: bar

        readonly property real value: root.done ? 1 : root.failed ? 0 : root.updates.progress

        visible: !root.failed
        width: parent.width
        height: Look.nothing ? 8 : Look.windows ? 4 : 8

        Row {
            visible: Look.nothing
            spacing: 4

            Repeater {
                id: dots

                model: Look.nothing ? Math.floor((bar.width + 4) / 12) : 0

                Rectangle {
                    required property int index

                    width: 8
                    height: 8
                    radius: 4
                    color: index < Math.round(bar.value * dots.count) ? Look.fg : Look.cardHover
                }
            }
        }
        Rectangle {
            visible: !Look.nothing
            anchors.fill: parent
            radius: height / 2
            color: Look.cardHover

            Rectangle {
                width: Math.max(height, parent.width * bar.value)
                height: parent.height
                radius: height / 2
                color: Look.accent

                Behavior on width {
                    NumberAnimation {
                        duration: Look.time(250)
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }
    }

    LookText {
        id: words

        width: parent.width
        soft: true
        maximumLineCount: 4
        elide: Text.ElideRight
        font.family: Look.smallFont
        font.pixelSize: 13
        text: root.failed ? [root.updates.explain(root.updates.run.error, root.updates.run.detail), root.updates.run.changed === false ? Tr.tr("Nothing was changed.") : ""].filter(Boolean).join(" ") : root.done ? root.updates.leftovers.join("\n") || (root.updates.run.kind === "rest" ? Tr.tr("Everything is installed.") : Tr.tr("Everything is up to date.")) : root.updates.sentence
        visible: text !== ""
    }

    Column {
        width: parent.width
        spacing: 2

        Repeater {
            model: root.updates.stages.length

            Item {
                id: stage

                required property int index
                readonly property var part: root.updates.stages[stage.index] ?? ({})
                readonly property bool now: stage.part.state === "now"

                width: parent.width
                height: 30

                Rectangle {
                    x: 6
                    anchors.verticalCenter: parent.verticalCenter
                    visible: stage.part.state === "waiting" || stage.now
                    width: 8
                    height: 8
                    radius: 4
                    color: stage.now ? Look.accent : "transparent"
                    border.width: stage.now ? 0 : 1
                    border.color: Look.subfg
                }
                LookIcon {
                    x: 2
                    anchors.verticalCenter: parent.verticalCenter
                    visible: stage.part.state === "done" || stage.part.state === "failed"
                    size: 16
                    name: stage.part.state === "failed" ? "close" : "check"
                    color: stage.part.state === "failed" ? Look.bad : Look.accent
                }
                LookText {
                    x: 32
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - amount.width - 8
                    wrapMode: Text.NoWrap
                    elide: Text.ElideRight
                    soft: stage.part.state === "waiting"
                    font.weight: stage.now ? Font.DemiBold : Font.Normal
                    text: root.updates.stageText(stage.part.key ?? "")
                }
                LookText {
                    id: amount

                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    soft: true
                    font.family: Look.smallFont
                    font.pixelSize: 12
                    wrapMode: Text.NoWrap
                    text: stage.now && root.updates.stepProgress >= 0 ? `${Math.floor(root.updates.stepProgress * 100)}%` : stage.part.key === "point" && stage.part.state === "done" ? Tr.tr("Saved") : ""
                }
            }
        }
    }

    LookText {
        width: parent.width
        soft: true
        font.pixelSize: 12
        visible: text !== ""
        text: root.updates.running ? (root.point ? Tr.tr("The system of before is saved as restore point %1. You can close this window, the update goes on.").arg(root.point) : Tr.tr("You can close this window, it goes on. Do not switch off the computer.")) : root.failed && root.updates.run.changed && root.point ? Tr.tr("You can go back to restore point %1, as the system was before.").arg(root.point) : ""
    }

    StillOld {
        width: parent.width
        old: root.updates.running ? null : root.updates.stillOld
    }

    Row {
        anchors.right: parent.right
        spacing: 8

        LookButton {
            text: root.updates.running ? Tr.tr("Hide") : root.needsRestart ? Tr.tr("Later") : Tr.tr("Close")
            onClicked: root.putAway()
        }
        LookButton {
            visible: root.failed && root.updates.run.changed === true && root.point !== ""
            primary: true
            text: Tr.tr("Go back")
            onClicked: root.updates.goBack(root.point)
        }
        LookButton {
            visible: AppRun.needsRootCopy(words.text)
            primary: true
            text: Tr.tr("Set up")
            onClicked: AppRun.rootCopy()
        }
        LookButton {
            visible: root.failed && root.updates.wantsRoom
            primary: true
            text: Tr.tr("Make room")
            onClicked: root.updates.makeRoom()
        }
        LookButton {
            visible: root.failed && root.updates.run.kind === "rest"
            primary: true
            text: Tr.tr("Try again")
            onClicked: root.updates.tryRest()
        }
        LookButton {
            visible: root.needsRestart
            primary: true
            text: Tr.tr("Restart now")
            onClicked: root.updates.restartNow()
        }
    }
}
