// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Temporary files: first what there is, then only what is ticked goes
Page {
    id: root

    readonly property var st: root.services?.storage ?? null
    readonly property var temp: root.st?.temporary ?? null
    readonly property var items: root.temp?.items ?? []
    property var ticked: null // null: as suggested
    property bool binTicked: false
    readonly property var chosen: root.ticked ?? root.items.filter(i => i.safe).map(i => i.id)
    readonly property real sum: root.items.filter(i => root.chosen.includes(i.id)).reduce((n, i) => n + i.size, 0) + (root.binTicked ? root.temp?.binSize ?? 0 : 0)

    Component.onCompleted: root.st?.look()

    Label {
        page: root
        width: parent.width
        wrapMode: Text.Wrap
        text: root.temp ? root.tr("Programs keep these files to be faster and make them again when they need them. Some take long to come back, such as downloaded packages or models. Close a program before you remove its files.") : root.st?.error ? "" : root.tr("Looking for temporary files...")
        soft: true
    }

    Row {
        topPadding: 12
        bottomPadding: 12
        spacing: 16
        visible: root.temp !== null

        PushButton {
            page: root
            primary: true
            enabled: root.sum > 0 && !root.st?.cleaning
            text: root.st?.cleaning ? root.tr("Removing...") : root.tr("Remove files")
            onClicked: ask.open()
        }
        Label {
            page: root
            height: 32
            verticalAlignment: Text.AlignVCenter
            text: root.tr("Total selected: %1").arg(root.st?.size(root.sum) ?? "")
        }
    }

    ErrorLabel {
        page: root
        text: root.st?.error ?? ""
    }

    CheckRow {
        page: root
        visible: (root.temp?.bin ?? 0) > 0
        title: root.tr("Recycle Bin")
        sub: root.tr("%1 items. They cannot be brought back afterwards").arg(root.temp?.bin ?? 0)
        value: root.st?.size(root.temp?.binSize ?? 0) ?? ""
        on: root.binTicked
        onClicked: root.binTicked = !root.binTicked
    }
    Repeater {
        model: root.items

        CheckRow {
            required property var modelData

            page: root
            title: modelData.id === "thumbnails" ? root.tr("Thumbnails") : modelData.id
            sub: modelData.id === "thumbnails" ? root.tr("Small previews of pictures and videos") : ""
            value: root.st.size(modelData.size)
            on: root.chosen.includes(modelData.id)
            onClicked: root.ticked = on ? root.chosen.filter(i => i !== modelData.id) : [...root.chosen, modelData.id]
        }
    }

    Dialog {
        id: ask

        page: root
        title: root.tr("Remove these files for good?")
        accept: root.tr("Remove files")
        onAccepted: {
            if (root.binTicked)
                root.st.emptyBin();
            if (root.chosen.length > 0)
                root.st.clean(root.chosen);
            root.ticked = [];
            root.binTicked = false;
        }

        Label {
            page: root
            width: parent.width
            wrapMode: Text.Wrap
            maximumLineCount: 8
            soft: true
            text: [...(root.binTicked ? [root.tr("Recycle Bin")] : []), ...root.chosen].join(", ")
        }
    }
}
