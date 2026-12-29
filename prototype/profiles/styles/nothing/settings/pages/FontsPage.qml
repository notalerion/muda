// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// The installed fonts, each written in itself. A press opens one: every face, where it is from, remove
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var fonts: root.services?.fonts ?? null
    readonly property var faces: root.fonts?.details?.faces ?? []
    readonly property bool own: root.faces.some(f => f.own)
    readonly property string sample: root.tr("The quick brown fox jumps over the lazy dog")
    property string opened: ""
    property bool sure: false
    property bool mineOnly: false
    property int shown: 20
    readonly property var found: {
        const q = search.text.trim().toLowerCase();
        return (root.fonts?.list ?? []).filter(f => (!root.mineOnly || f.own) && f.family.toLowerCase().includes(q));
    }

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    function open(family: string): void {
        root.sure = false;
        root.opened = root.opened === family ? "" : family;
        if (root.opened !== "")
            root.fonts.show(family);
    }

    onFoundChanged: root.shown = 20
    Component.onCompleted: {
        if (root.fonts) {
            root.fonts.message = "";
            root.fonts.error = "";
            root.fonts.load();
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Add")

        DropArea {
            id: drop

            width: parent?.width ?? 0
            height: put.height
            keys: ["text/uri-list"]
            onDropped: event => {
                event.accept();
                root.fonts?.install(event.urls);
            }

            Line {
                id: put

                kit: root.kit
                icon: "font"
                title: drop.containsDrag ? root.tr("Let go to install") : root.tr("Drop font files here")
                sub: root.fonts?.message || root.tr("Only for you, no password needed")
                actions: root.fonts?.picker ? [{ text: root.tr("Choose a file"), off: root.fonts.busy, run: () => root.fonts.choose() }] : []
            }
        }
        Line {
            kit: root.kit
            visible: sub !== ""
            bad: true
            title: root.tr("That did not work")
            sub: root.fonts?.error ?? ""
        }
    }

    Group {
        kit: root.kit
        title: root.fonts?.ready ? root.tr("Fonts found: %1").arg(root.found.length) : root.tr("One moment...")

        Entry {
            id: search

            kit: root.kit
            title: root.tr("Search")
        }
        Toggle {
            kit: root.kit
            title: root.tr("Only those installed by me")
            on: root.mineOnly
            onMoved: v => root.mineOnly = v
        }
        Repeater {
            model: root.found.slice(0, root.shown)

            Column {
                id: entry

                required property var modelData
                readonly property bool open: root.opened === entry.modelData.family

                width: parent?.width ?? 0

                Rectangle {
                    width: parent.width
                    height: 76
                    radius: root.kit?.cardRadius ?? 16
                    color: area.containsMouse ? (root.kit?.cardHover ?? "#1a1a1a") : "transparent"

                    Sample {
                        x: 18
                        y: 12
                        width: parent.width - 36
                        family: entry.modelData.family
                        file: entry.modelData.file
                        text: root.sample
                        font.pixelSize: 20
                        maximumLineCount: 1
                    }
                    Text {
                        x: 18
                        y: 48
                        width: parent.width - 36
                        text: [entry.modelData.family, entry.modelData.faces > 1 ? root.tr("%1 font faces").arg(entry.modelData.faces) : "", entry.modelData.own ? root.tr("Installed by me") : ""].filter(Boolean).join(" · ")
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: root.kit?.subfg ?? "#8c8c8c"
                        font.family: root.kit?.monoFont ?? "Space Mono"
                        font.pixelSize: 11
                    }
                    MouseArea {
                        id: area

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.open(entry.modelData.family)
                    }
                }
                Loader {
                    width: parent.width
                    active: entry.open
                    visible: active
                    sourceComponent: details
                }
            }
        }
        Line {
            kit: root.kit
            visible: root.found.length > root.shown
            title: root.tr("%1 more").arg(root.found.length - root.shown)
            actions: [{ text: root.tr("Show more"), run: () => root.shown += 40 }]
        }
    }

    Component {
        id: details

        Column {
            Entry {
                id: words

                kit: root.kit
                title: root.tr("Your own text")
                hint: root.sample
            }
            Repeater {
                model: root.faces.filter(f => f.style).slice(0, 24)

                Column {
                    id: face

                    required property var modelData

                    x: 18
                    width: parent.width - 36
                    spacing: 2
                    bottomPadding: 12

                    Text {
                        text: face.modelData.style
                        textFormat: Text.PlainText
                        color: root.kit?.subfg ?? "#8c8c8c"
                        font.family: root.kit?.monoFont ?? "Space Mono"
                        font.pixelSize: 11
                    }
                    Sample {
                        width: parent.width
                        family: root.opened
                        file: face.modelData.file
                        text: words.text || root.sample
                        font.styleName: face.modelData.style
                        font.pixelSize: 28
                        maximumLineCount: 2
                    }
                }
            }
            Words {
                kit: root.kit
                text: [
                    [root.tr("Font file"), root.faces[0]?.file],
                    [root.tr("Version"), root.faces[0]?.version],
                    [root.tr("Manufacturer"), root.faces[0]?.maker],
                    [root.tr("Designer"), root.faces[0]?.designer],
                    [root.tr("Copyright"), root.faces[0]?.copyright],
                    [root.tr("License description"), root.faces[0]?.license]
                ].filter(l => l[1]).map(l => `${l[0]}: ${l[1]}`).join("\n")
            }
            Line {
                kit: root.kit
                visible: root.faces.length > 0
                title: !root.own ? root.tr("This font belongs to the system.") : root.sure ? root.tr("Uninstall %1?").arg(root.opened) : root.tr("Uninstall")
                sub: !root.own ? "" : root.sure ? root.tr("Programs that use this font show another one instead.") : root.tr("Its files go to the Recycle Bin")
                actions: !root.own ? [] : !root.sure ? [{ text: root.tr("Uninstall"), off: root.fonts.busy, run: () => root.sure = true }] : [
                    { text: root.tr("Cancel"), run: () => root.sure = false },
                    {
                        text: root.tr("Uninstall"),
                        bad: true,
                        off: root.fonts.busy,
                        run: () => root.fonts.remove(root.opened, ok => {
                            if (ok)
                                root.opened = "";
                        })
                    }
                ]
            }
        }
    }

    // Also shows a font that was installed after this program started
    component Sample: Text {
        id: sampleText

        property string family: ""
        property string file: ""
        readonly property bool known: root.fonts?.loaded.includes(sampleText.family) ?? true

        font.family: !sampleText.known && fresh.status === FontLoader.Ready ? fresh.name : sampleText.family
        color: root.kit?.fg ?? "#f2f2f2"
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        elide: Text.ElideRight

        FontLoader {
            id: fresh

            source: sampleText.known || sampleText.file === "" ? "" : "file://" + sampleText.file.split("/").map(encodeURIComponent).join("/")
        }
    }
}
