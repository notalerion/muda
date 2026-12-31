// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Quickshell
import "../kit" as Kit

Column {
    id: root

    property var look: null
    property var shown: ({})
    property string note: ""

    readonly property var pictures: {
        if (shown.type === "folder")
            return ["folder", "inode-directory"];
        const mime = shown.mime || "application/octet-stream";
        return [mime.replace("/", "-"), `${mime.split("/")[0]}-x-generic`, "text-x-generic", "unknown"];
    }

    spacing: 8

    function tr(text: string): string {
        return text;
    }

    Image {
        anchors.horizontalCenter: parent.horizontalCenter
        width: 128
        height: 128
        sourceSize: Qt.size(256, 256)
        source: root.pictures.map(n => Quickshell.iconPath(n, true)).find(p => p) ?? ""
    }

    Repeater {
        model: [root.shown.name ?? "", root.amount(), root.when(), root.note].filter(t => t)

        Text {
            required property string modelData
            required property int index

            width: root.width
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
            text: modelData
            color: index === 0 ? root.look.text : root.look.dim
            font.family: root.look.font
            font.pixelSize: index === 0 ? 18 : 13
        }
    }

    function amount(): string {
        if (shown.type === "folder")
            return shown.items < 0 ? "" : shown.items === 1 ? tr("1 item") : tr("%1 items").arg(shown.items);
        return shown.size >= 0 ? Kit.Size.words(shown.size) : "";
    }

    function when(): string {
        return shown.changed ? new Date(shown.changed * 1000).toLocaleString(Qt.locale(), Locale.ShortFormat) : "";
    }
}
