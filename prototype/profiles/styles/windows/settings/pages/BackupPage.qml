// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Settings > Accounts > Backup, with the options of File History
Page {
    id: root

    readonly property var care: root.services?.care ?? null
    readonly property bool set: Boolean(root.care?.target)
    property var held: null

    onCareChanged: {
        if (root.care && !root.held) {
            root.held = root.care;
            root.held.hold(true);
        }
    }
    Component.onDestruction: root.held?.hold(false)

    Card {
        page: root

        Label {
            page: root
            width: parent.width - go.width - 24
            text: root.set ? root.care.where : root.tr("Back up your files")
            font.weight: Font.DemiBold
        }
        Label {
            page: root
            y: 24
            width: parent.width - go.width - 24
            wrapMode: Text.Wrap
            soft: true
            font.pixelSize: 12
            text: root.care?.sentence ?? ""
        }
        PushButton {
            id: go

            page: root
            y: 5
            anchors.right: parent.right
            primary: !root.care?.running
            enabled: Boolean(root.care?.backup.tool)
            text: !root.set ? root.tr("Set up") : root.care.running ? root.tr("Stop") : root.tr("Back up now")
            onClicked: !root.set ? root.go(1104, -1) : root.care.running ? root.care.stop() : root.care.start()
        }
        Rectangle {
            y: 50
            visible: Boolean(root.care?.running)
            width: parent.width
            height: visible ? 4 : 0
            radius: 2
            color: root.kit?.trackBg ?? "#545454"

            Rectangle {
                width: parent.width * (root.care?.progress.part ?? 0)
                height: 4
                radius: 2
                color: root.kit?.accent ?? "#4cc2ff"
            }
        }
    }
    ErrorLabel {
        page: root
        text: root.care?.error ?? ""
    }

    Column {
        width: parent.width
        spacing: 4
        visible: root.set

        LinkRow {
            page: root
            icon: "history"
            title: root.tr("Restore files")
            sub: root.tr("Look into the copies, also for what was deleted")
            onOpened: {
                root.care.shown = null;
                root.go(1105, -1);
            }
        }
        ValueRow {
            page: root
            icon: "info"
            title: root.tr("Last copy")
            sub: root.care?.lastText ?? ""
        }
        ButtonRow {
            page: root
            icon: "file_check"
            title: root.tr("Check that it can be read back")
            sub: root.care?.testText ?? ""
            button: root.tr("Check")
            ready: !root.care?.searching && !root.care?.running
            onPressed: root.care.test()
        }

        Heading {
            page: root
            text: root.tr("Backup options")
        }
        SwitchRow {
            page: root
            icon: "schedule"
            title: root.tr("Automatically back up my files")
            sub: root.tr("A missed time is made up for. On battery it waits")
            on: Boolean(root.care?.plan.on)
            onMoved: on => root.care.setPlan("on", on)
        }
        ComboRow {
            page: root
            z: 9
            icon: "update"
            title: root.tr("Back up my files")
            choices: root.care?.times ?? []
            value: root.care?.plan.every ?? null
            onPicked: value => root.care.setPlan("every", value)
        }
        ComboRow {
            page: root
            z: 8
            icon: "storage"
            title: root.tr("Keep my backups")
            sub: root.tr("The older, the fewer: each hour, each day, each month, each year")
            choices: root.care?.keeps ?? []
            value: root.care?.plan.keep ?? null
            onPicked: value => root.care.setPlan("keep", value)
        }

        Heading {
            page: root
            text: root.tr("Back up these folders")
        }
        SwitchRow {
            page: root
            icon: "home"
            title: root.tr("Everything in your home folder")
            sub: root.tr("With the settings of programs. Without the bin and temporary files")
            on: Boolean(root.care?.wholeHome)
            onMoved: on => root.care.setWhole(on)
        }
        Repeater {
            model: root.care?.folders ?? []

            SwitchRow {
                required property var modelData

                page: root
                icon: "folder"
                title: modelData.title
                sub: modelData.title === modelData.path ? "" : modelData.path
                on: modelData.on
                onMoved: on => root.care.setFolder(modelData.path, on)
            }
        }
        Card {
            page: root

            Field {
                page: root
                width: parent.width
                label: root.tr("Another folder: its path, then Enter")
                hint: "/srv/photos"
                onAccepted: {
                    root.care.setFolder(text, true);
                    text = "";
                }
            }
        }

        Heading {
            page: root
            text: root.tr("Exclude these")
        }
        Repeater {
            model: root.care?.skips ?? []

            SwitchRow {
                required property var modelData

                page: root
                icon: ({ games: "games", machines: "computer", code: "terminal", downloads: "download" })[modelData.key]
                title: modelData.title
                sub: modelData.sub
                on: modelData.on
                onMoved: on => root.care.setSkip(modelData.key, on)
            }
        }
        Repeater {
            model: root.care?.plan.patterns ?? []

            ButtonRow {
                required property string modelData

                page: root
                icon: "draft"
                title: modelData
                button: root.tr("Remove")
                onPressed: root.care.removePattern(modelData)
            }
        }
        Card {
            page: root

            Field {
                page: root
                width: parent.width
                label: root.tr("Other names: a name, a path or *.tmp, then Enter")
                hint: "*.tmp"
                onAccepted: {
                    root.care.addPattern(text);
                    text = "";
                }
            }
        }

        Heading {
            page: root
            text: root.tr("Place")
        }
        LinkRow {
            page: root
            icon: "storage"
            title: root.tr("Back up to a different place")
            sub: root.tr("The copies at the old one stay there")
            onOpened: root.go(1104, -1)
        }
        ButtonRow {
            page: root
            icon: "delete"
            title: root.tr("Stop using this backup")
            sub: root.tr("The copies are not deleted")
            button: root.tr("Stop using")
            ready: !root.care?.running
            onPressed: ask.open()
        }
    }

    Dialog {
        id: ask

        page: root
        title: root.tr("Stop using this backup?")
        accept: root.tr("Stop using")
        onAccepted: root.care.forget()

        Label {
            page: root
            width: parent.width
            wrapMode: Text.Wrap
            soft: true
            text: root.tr("The place and its password are forgotten on this computer. The copies stay and can be connected again with the password.")
        }
    }
}
