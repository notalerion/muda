// SPDX-License-Identifier: GPL-3.0-or-later
// The page General: one file, folder, app or drive, or several at once
// From: ../properties.qml
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Column {
    id: root

    required property var ui
    readonly property var texts: ui.texts
    readonly property var items: ui.facts.items
    readonly property var item: ui.item
    readonly property var drive: item?.drive ?? null
    readonly property bool file: item?.kind === "file"

    Item {
        width: parent.width
        height: 40

        Picture {
            size: 32
            mipmap: true
            names: root.ui.pictures
        }

        InputBox {
            value: root.ui.changes.name ?? (root.drive ? root.ui.driveName : root.item?.name ?? "")

            visible: root.item !== null
            x: 70
            y: 5
            width: parent.width - 70
            height: 23
            ui: root.ui
            size: 12
            pad: 5
            radius: 3
            color: root.ui.sheet.field
            border.color: root.ui.sheet.edge
            input.readOnly: !root.item?.movable || root.drive !== null
            onEdited: root.ui.change("name", text, root.item.name)
        }

        Words {
            visible: root.item === null
            x: 70
            y: 9
            ui: root.ui
            text: {
                const folders = root.items.filter(i => i.kind !== "file").length;
                return root.texts.amount(root.ui.facts.count - folders, folders);
            }
        }
    }

    Etched { ui: root.ui }

    Fact {
        ui: root.ui
        name: root.file ? root.ui.tr("Type of file:") : root.ui.tr("Type:")
        value: root.texts.kindOfAll(root.items)
    }

    Fact {
        ui: root.ui
        name: root.ui.tr("File system:")
        value: root.drive?.system ?? ""
    }

    Item {
        visible: root.file && !root.item.link && root.ui.kind !== "app"
        width: parent.width
        height: 29

        Words {
            anchors.verticalCenter: parent.verticalCenter
            ui: root.ui
            text: root.ui.tr("Opens with:")
        }

        Picture {
            visible: Boolean(root.item?.opens)
            x: 82
            anchors.verticalCenter: parent.verticalCenter
            names: [root.item?.opens?.icon, "application-x-executable"]
        }

        Words {
            x: root.item?.opens ? 104 : 82
            width: changeButton.x - x - 6
            anchors.verticalCenter: parent.verticalCenter
            ui: root.ui
            text: root.item?.opens?.name ?? root.ui.tr("Pick an app")
        }

        PushButton {
            id: changeButton

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            ui: root.ui
            text: root.ui.tr("Change...")
            onClicked: root.ui.chooseApp()
        }
    }

    Etched {
        visible: root.file
        ui: root.ui
    }

    Repeater {
        model: root.drive ? [] : [
            [root.ui.tr("Location:"), root.texts.placeOfAll(root.items)],
            [root.ui.tr("Target:"), root.item?.link ?? ""]
        ]

        Fact {
            required property var modelData

            ui: root.ui
            name: modelData[0]
            value: modelData[1]
        }
    }

    Fact {
        ui: root.ui
        name: root.ui.tr("Size:")
        value: root.drive ? "" : root.texts.wholeSize(root.ui.counted.bytes)
    }

    Fact {
        ui: root.ui
        name: root.ui.tr("Size on disk:")
        value: root.drive ? "" : root.texts.wholeSize(root.ui.counted.disk)
    }

    Fact {
        ui: root.ui
        name: root.ui.tr("Contains:")
        value: root.ui.kind === "folder" ? root.texts.amount(root.ui.counted.files, root.ui.counted.folders) : ""
    }

    Etched {
        visible: root.item !== null && root.drive === null
        ui: root.ui
    }

    Repeater {
        model: root.item === null || root.drive ? [] : [
            [root.ui.tr("Created:"), root.item.created],
            [root.ui.tr("Modified:"), root.file ? root.item.modified : 0],
            [root.ui.tr("Accessed:"), root.file ? root.item.accessed : 0]
        ]

        Fact {
            required property var modelData

            ui: root.ui
            name: modelData[0]
            value: root.texts.longDate(modelData[1])
        }
    }

    Loader {
        width: parent.width
        active: root.drive !== null
        visible: active
        sourceComponent: DriveSpace {
            ui: root.ui
            drive: root.drive
            path: root.item.path
        }
    }

    Etched {
        visible: root.drive === null
        ui: root.ui
    }

    Item {
        id: attributes

        readonly property bool listed: root.ui.facts.count === root.items.length

        visible: root.drive === null
        width: parent.width
        height: 44

        Words {
            y: 4
            ui: root.ui
            text: root.ui.tr("Attributes:")
        }

        Tick {
            id: readOnlyTick

            readonly property bool all: root.items.every(i => i.kind === "file" && i.readonly)
            readonly property bool none: root.items.every(i => i.kind === "file" && !i.readonly)

            x: 82
            y: 3
            ui: root.ui
            enabled: attributes.listed && root.items.every(i => i.mine && !i.link)
            text: root.ui.kind === "folder" ? root.ui.tr("Read-only (Only applies to files in folder)") : root.ui.tr("Read-only")
            on: root.file ? !(root.ui.mode & 128) : root.ui.changes.readonly ?? all
            some: !root.file && root.ui.changes.readonly === undefined && !all && !none
            onToggled: {
                if (root.file)
                    root.ui.setBits(on ? 128 : 146, on);
                else
                    root.ui.change("readonly", some || !on, all ? true : none ? false : null);
            }
        }

        Tick {
            readonly property bool was: root.items.every(i => i.hidden)
            readonly property bool mixed: !was && root.items.some(i => i.hidden)

            x: root.ui.kind === "folder" ? 82 : 82 + readOnlyTick.implicitWidth + 28
            y: root.ui.kind === "folder" ? 24 : 3
            ui: root.ui
            enabled: attributes.listed && root.items.every(i => i.movable)
            text: root.ui.tr("Hidden")
            on: root.ui.changes.hidden ?? was
            some: mixed && root.ui.changes.hidden === undefined
            onToggled: root.ui.change("hidden", some || !on, mixed ? null : was)
        }
    }
}
