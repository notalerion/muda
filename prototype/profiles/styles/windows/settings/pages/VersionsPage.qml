// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// The tab "Previous Versions" of a file's properties
Page {
    id: root

    readonly property var care: root.services?.care ?? null
    readonly property var file: root.care?.file ?? null

    onCareChanged: root.care?.takeWanted()
    Component.onCompleted: root.care?.takeWanted()

    Label {
        page: root
        width: parent.width
        elide: Text.ElideMiddle
        font.pixelSize: 20
        font.weight: Font.DemiBold
        text: root.file?.path.split("/").pop() ?? root.tr("Choose a file in the file manager: right click, Previous versions")
    }
    Label {
        page: root
        width: parent.width
        elide: Text.ElideMiddle
        bottomPadding: 8
        soft: true
        text: root.file?.path ?? ""
    }
    Label {
        page: root
        width: parent.width
        visible: text !== ""
        wrapMode: Text.Wrap
        soft: true
        text: root.care?.searching ? root.tr("One moment...") : root.care?.restored ? root.tr("Restored: %1").arg(root.care.restored) : root.file?.versions?.length === 0 && !root.care?.error ? root.tr("There are no previous versions. It was made after the last backup, or it is left out.") : ""
    }
    ErrorLabel {
        page: root
        text: root.care?.error ?? ""
    }
    Repeater {
        model: root.file?.versions ?? []

        Expander {
            id: version

            required property var modelData
            required property int index

            page: root
            open: version.index === 0
            icon: root.file.folder ? "folder" : "draft"
            title: root.care.when(version.modelData.time)
            sub: version.modelData.same ? root.tr("As it is now") : ""
            value: version.modelData.size >= 0 ? root.care.size(version.modelData.size) : ""

            Row {
                leftPadding: 58
                topPadding: 4
                bottomPadding: 16
                spacing: 8

                PushButton {
                    page: root
                    enabled: !root.care?.searching
                    text: root.tr("Open")
                    onClicked: root.care.restore(version.modelData.copy, root.file.path, "look")
                }
                PushButton {
                    page: root
                    enabled: !root.care?.searching
                    text: root.tr("Restore")
                    onClicked: root.care.restore(version.modelData.copy, root.file.path, "here")
                }
                PushButton {
                    page: root
                    enabled: !root.care?.searching
                    text: root.tr("Copy beside it")
                    onClicked: root.care.restore(version.modelData.copy, root.file.path, "beside")
                }
            }
        }
    }
    Label {
        page: root
        width: parent.width
        visible: (root.file?.versions?.length ?? 0) > 0
        topPadding: 8
        wrapMode: Text.Wrap
        soft: true
        font.pixelSize: 12
        text: root.tr("Restore does not overwrite: the present one stays, with \"before\" and the date in its name.")
    }
}
