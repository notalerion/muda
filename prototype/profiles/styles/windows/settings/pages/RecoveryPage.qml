// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// System > Recovery: restore points, the update of before, the Muda of before
Page {
    id: root

    readonly property var updates: root.services?.updates ?? null
    property var point: null

    Component.onCompleted: root.updates?.refresh()

    Label {
        page: root
        width: root.width
        bottomPadding: 12
        soft: true
        wrapMode: Text.Wrap
        elide: Text.ElideNone
        text: root.updates?.running ? `${root.updates.headline}. ${root.updates.sentence}` : root.updates?.waysText ?? ""
    }
    ErrorLabel {
        page: root
        width: root.width
        text: root.updates?.error || (root.updates?.level === "failed" ? root.updates.sentence : "")
    }
    ButtonRow {
        page: root
        visible: root.updates?.run.kind === "back" && root.updates.run.state === "done"
        icon: "update"
        title: root.tr("Restart to finish going back")
        sub: root.tr("The system of today stays as %1").arg(root.updates?.run.kept || "-")
        button: root.tr("Restart now")
        onPressed: root.updates.restartNow()
    }
    ButtonRow {
        page: root
        visible: Boolean(root.updates?.ways.started)
        icon: "history"
        title: root.tr("Keep the state you started")
        sub: root.tr("Restore point %1 runs now, only until the next start").arg(root.updates?.ways.started ?? "")
        button: root.tr("Keep")
        ready: !root.updates?.busy
        onPressed: root.updates.goBack(root.updates.ways.started)
    }

    Heading {
        page: root
        text: root.tr("Recovery options")
    }
    ButtonRow {
        page: root
        icon: "history"
        title: root.tr("Uninstall the last update")
        sub: root.updates?.undoText ?? ""
        button: root.tr("Go back")
        ready: Boolean(root.updates?.undo.count > 0 && root.updates.undo.missing.length === 0 && !root.updates.busy)
        onPressed: undo.open()
    }
    ButtonRow {
        page: root
        icon: "monitor"
        title: root.tr("The Muda of before")
        sub: root.updates?.muda.previous?.length > 0 ? root.updates.muda.previous[0] : root.tr("There is none")
        button: root.tr("Go back")
        ready: Boolean(root.updates?.muda.previous?.length > 0 && !root.updates.busy)
        onPressed: root.updates.mudaBack()
    }

    Heading {
        page: root
        text: root.tr("System protection")
    }
    ButtonRow {
        page: root
        visible: Boolean(root.updates?.ways.canPrepare)
        icon: "shield"
        title: root.tr("Set up restore points")
        sub: root.tr("With snapper: ten at most, the oldest go by themselves")
        button: root.tr("Configure")
        ready: !root.updates?.busy
        onPressed: root.updates.prepare()
    }
    SwitchRow {
        page: root
        visible: Boolean(root.updates?.hasPoints)
        icon: "shield"
        title: root.tr("Create a restore point before each update")
        sub: root.tr("If it cannot be made, the update does not start")
        on: Boolean(root.updates?.settings.point)
        onMoved: on => root.updates.set("point", on)
    }
    ButtonRow {
        page: root
        visible: Boolean(root.updates?.hasPoints)
        icon: "add_circle"
        title: root.tr("Create a restore point now")
        button: root.tr("Create")
        ready: !root.updates?.busy
        onPressed: root.updates.makePoint()
    }
    ButtonRow {
        page: root
        icon: "startup"
        title: root.tr("Advanced startup")
        sub: root.updates?.menuText ?? ""
        button: root.updates?.ways.menu === "on" || root.updates?.ways.menu === "limine" ? root.tr("On") : root.tr("Turn on")
        ready: root.updates?.ways.menu === "off" && !root.updates.busy
        onPressed: root.updates.showInMenu()
    }
    Expander {
        page: root
        visible: Boolean(root.updates?.hasPoints)
        icon: "history"
        title: root.tr("System Restore")
        sub: root.updates?.ways.at > 0 ? root.tr("Seen: %1").arg(root.updates.timeText(root.updates.ways.at)) : root.tr("Looking for restore points asks for your password")
        value: root.updates?.points.length > 0 ? String(root.updates.points.length) : ""
        open: true

        Repeater {
            model: root.updates?.points ?? []

            InnerRow {
                id: row

                required property var modelData

                page: root
                title: modelData.text || root.tr("Restore point %1").arg(modelData.id)
                sub: modelData.date

                PushButton {
                    page: root
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    enabled: !root.updates.busy
                    text: root.tr("Restore")
                    onClicked: {
                        root.point = row.modelData;
                        sure.open();
                    }
                }
            }
        }
        InnerRow {
            page: root
            title: ""

            Link {
                x: 58
                page: root
                anchors.verticalCenter: parent.verticalCenter
                text: root.tr("Look for restore points")
                onClicked: {
                    if (!root.updates.busy)
                        root.updates.findPoints();
                }
            }
        }
    }

    Dialog {
        id: sure

        page: root
        title: root.tr("Go back to this restore point?")
        accept: root.tr("Restore")
        onAccepted: root.updates.goBack(root.point.id)

        Label {
            page: root
            width: parent.width
            wrapMode: Text.Wrap
            elide: Text.ElideNone
            text: `${root.point?.text ?? ""}\n${root.point?.date ?? ""}\n\n${root.tr("Programs and settings of the system as they were then, from the next start on. Your own files stay. Your password goes back too, that of the disk stays.")}`
        }
    }
    Dialog {
        id: undo

        page: root
        title: root.tr("Uninstall the last update?")
        accept: root.tr("Go back")
        onAccepted: root.updates.undoLast()

        Label {
            page: root
            width: parent.width
            wrapMode: Text.Wrap
            elide: Text.ElideNone
            text: `${root.updates?.undoText ?? ""}. ${root.tr("Your own files stay.")}`
        }
    }
}
