// SPDX-License-Identifier: GPL-3.0-or-later
// Page of a program: at the left what it is and the button, which stays while the rest scrolls; at the right
// pictures, words, news and what it may do. One column in a narrow window
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import "kit" as Kit
import "parts" as Parts

Flickable {
    id: root

    property var ui: null
    readonly property var model: ui.model
    readonly property var app: model.app
    readonly property var now: app ? model.actionOf(app.id) : null
    readonly property bool wide: width >= 860
    readonly property int edge: width >= 700 ? 28 : 16
    property bool allWords: false
    property bool allSources: false
    signal enlarge(index: int)

    onAppChanged: if (!app || app.id !== shownId) {
        shownId = app?.id ?? "";
        allWords = allSources = false;
        contentY = 0;
    }
    property string shownId: ""

    contentHeight: (wide ? Math.max(side.height, main.height) : side.height + 16 + main.height) + 48
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: Kit.Bar {
        ui: root.ui
    }

    component Fact: Item {
        id: fact

        property string name: ""
        property string value: ""

        visible: value !== ""
        width: parent.width
        height: 20

        Kit.Words {
            id: factName

            ui: root.ui
            size: 13
            color: root.ui.dim
            text: fact.name
        }

        Kit.Words {
            anchors.right: parent.right
            width: Math.min(implicitWidth, parent.width - factName.width - 12)
            ui: root.ui
            size: 13
            text: fact.value
        }
    }

    Rectangle {
        id: side

        visible: root.app !== null
        x: root.edge
        // Stays in view while the right side scrolls
        y: 20 + (root.wide && height + 40 < root.height ? Math.max(0, root.contentY) : 0)
        width: root.wide ? 304 : root.width - 2 * root.edge
        height: about.height + 44
        radius: 8
        color: root.ui.card
        border.color: root.ui.cardStroke

        Column {
            id: about

            x: 22
            y: 22
            width: parent.width - 44
            spacing: 6

            AppIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                ui: root.ui
                size: 112
                source: root.app?.icon ?? ""
            }

            Item {
                width: 1
                height: 6
            }

            Kit.Words {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                maximumLineCount: 3
                ui: root.ui
                size: 24
                strong: true
                text: root.app?.name ?? ""
                Accessible.role: Accessible.Heading
            }

            Row {
                visible: (root.app?.developer ?? "") !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 5

                Kit.Words {
                    width: Math.min(implicitWidth, about.width - 24)
                    ui: root.ui
                    size: 14
                    color: root.ui.accentColor
                    text: root.app?.developer ?? ""
                }

                Glyph {
                    visible: root.app?.verified ?? false
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root.ui
                    size: 14
                    name: "verified-filled"
                    color: root.ui.accentColor
                    Accessible.role: Accessible.Graphic
                    Accessible.name: root.model.tr("The maker is known")
                }
            }

            Kit.Words {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                maximumLineCount: 4
                ui: root.ui
                size: 14
                color: root.ui.dim
                text: root.app?.summary ?? ""
            }

            Item {
                width: 1
                height: 8
            }

            Get {
                width: parent.width
                ui: root.ui
                big: true
                ident: root.app?.id ?? ""
            }

            Parts.PushButton {
                visible: root.now?.state === "update" && root.app?.open === true
                width: parent.width
                height: 36
                ui: root.ui
                text: root.model.tr("Open")
                onClicked: root.model.launch(root.app.id)
            }

            Parts.PushButton {
                visible: root.model.canRemove(root.app?.id ?? "")
                width: parent.width
                height: 36
                ui: root.ui
                text: root.model.tr("Remove")
                onClicked: root.model.remove(root.app.id)
            }

            Repeater {
                model: root.model.offers

                Parts.PushButton {
                    required property var modelData

                    width: about.width
                    height: 36
                    ui: root.ui
                    text: modelData.text
                    hint: modelData.text
                    onClicked: root.model.takeOffer(modelData)
                }
            }

            Kit.Words {
                visible: root.app?.keep === true
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                ui: root.ui
                color: root.ui.dim
                text: root.model.tr("The system or Muda needs it, so it stays.")
            }

            Item {
                width: 1
                height: 8
            }

            Fact {
                name: root.now?.state === "get" ? root.model.tr("Download") : root.model.tr("Size")
                value: root.model.sizeText(root.now?.state === "get" ? root.app?.download || root.app?.size || 0 : root.app?.size ?? 0)
            }
            Fact {
                name: root.model.tr("Version")
                value: root.app?.newVersion ? root.model.tr("%1, new: %2").arg(root.app.version).arg(root.app.newVersion) : root.app?.version ?? ""
            }
            Fact {
                name: root.model.tr("Licence")
                value: root.app?.licence ?? ""
            }
            Fact {
                name: root.model.tr("Comes from")
                value: root.app ? root.model.sourceText(root.app.id) : ""
            }
        }
    }

    Column {
        id: main

        x: root.wide ? side.x + side.width + 16 : root.edge
        y: root.wide ? 20 : side.y + side.height + 16
        width: root.width - x - root.edge
        spacing: 12

        // From other users: said before anything else
        Rectangle {
            visible: root.app?.source === "aur"
            width: parent.width
            height: warning.height + 28
            radius: 8
            color: root.ui.warnBack
            border.color: root.ui.cardStroke

            Glyph {
                x: 18
                y: 16
                ui: root.ui
                name: "warning"
                color: root.ui.warn
            }

            Column {
                id: warning

                x: 48
                y: 14
                width: parent.width - 64
                spacing: 4

                Kit.Words {
                    width: parent.width
                    wrapMode: Text.Wrap
                    ui: root.ui
                    size: 14
                    strong: true
                    text: root.model.aurWarning
                }

                Kit.Words {
                    readonly property var a: root.app?.aur ?? null

                    visible: a !== null
                    width: parent.width
                    wrapMode: Text.Wrap
                    ui: root.ui
                    size: 13
                    text: !a ? "" : [(a.votes === 1 ? root.model.tr("1 person voted for it") : root.model.tr("%1 people voted for it").arg(a.votes)), a.submitted > 0 ? root.model.tr("here since %1").arg(root.model.dateText(a.submitted)) : "", a.updated > 0 ? root.model.tr("last changed %1").arg(root.model.dateText(a.updated)) : "",
                        a.orphan ? root.model.tr("nobody looks after it") : "", a.outdated > 0 ? root.model.tr("reported as too old") : ""].filter(w => w).join(", ") + "."
                }
            }
        }

        Block {
            id: gallery

            // Gone when none of them could be loaded
            visible: (root.app?.pictures ?? []).some(p => root.model.pictures[root.model.pictureName(root.app.id, p.index, "small")] !== "none")
            ui: root.ui
            title: root.model.tr("Pictures")

            ListView {
                id: strip

                readonly property string shownOf: root.app?.id ?? ""
                onShownOfChanged: strip.positionViewAtBeginning()

                width: parent.width
                height: Math.round(Math.min(280, Math.max(160, width * 0.42)))
                orientation: ListView.Horizontal
                spacing: 10
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: Kit.KeyedRows {
                    objectProp: "key"
                    rows: (root.app?.pictures ?? []).map(p => Object.assign({ key: `${root.app.id}/${p.index}` }, p))
                }

                delegate: Shot {
                    id: shot

                    required property var modelData

                    width: Math.min(strip.width, Math.round(strip.height * (shape || (modelData.width > 0 && modelData.height > 0 ? modelData.width / modelData.height : 16 / 9))))
                    height: strip.height
                    radius: 6
                    ui: root.ui
                    app: root.app?.id ?? ""
                    index: modelData.index
                    backdrop: false
                    fill: false

                    Glyph {
                        visible: !shot.there
                        anchors.centerIn: parent
                        ui: root.ui
                        size: 32
                        name: "screen"
                        color: root.ui.off
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: shot.there
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.enlarge(shot.index)
                    }
                }

                component Turn: Parts.PushButton {
                    property int way: 1

                    parent: gallery
                    y: strip.y + Math.round((strip.height - height) / 2) + 48
                    width: 28
                    height: 44
                    ui: root.ui
                    bare: true
                    color: root.ui.menu
                    onClicked: {
                        glide.to = Math.max(0, Math.min(strip.contentWidth - strip.width, strip.contentX + way * strip.width * 0.8));
                        glide.restart();
                    }
                }

                Turn {
                    visible: !strip.atXBeginning
                    x: 8
                    way: -1
                    text: root.model.tr("Back")
                    glyph: "chevron-right"
                    rotation: 180
                }

                Turn {
                    visible: !strip.atXEnd
                    x: gallery.width - width - 8
                    text: root.model.tr("More pictures")
                    glyph: "chevron-right"
                }

                NumberAnimation {
                    id: glide

                    target: strip
                    property: "contentX"
                    duration: root.ui.time(333)
                    easing.type: Easing.OutCubic
                }
            }
        }

        Block {
            visible: (root.app?.about ?? "") !== ""
            ui: root.ui
            title: root.model.tr("Description")

            Kit.Words {
                id: words

                width: parent.width
                ui: root.ui
                size: 14
                lineHeight: 1.25
                wrapMode: Text.Wrap
                maximumLineCount: root.allWords ? 400 : 6
                text: root.app?.about ?? ""
            }

            Parts.PushButton {
                visible: words.truncated || root.allWords
                x: -12
                ui: root.ui
                flat: true
                text: root.allWords ? root.model.tr("Show less") : root.model.tr("Show more")
                onClicked: root.allWords = !root.allWords
            }
        }

        Block {
            readonly property var last: root.app?.news?.[0] ?? null

            visible: (last?.text ?? "") !== ""
            ui: root.ui
            title: root.model.tr("What is new")

            Kit.Words {
                width: parent.width
                ui: root.ui
                color: root.ui.dim
                text: [parent.parent.last?.version ?? "", root.model.dateText(parent.parent.last?.at ?? 0)].filter(w => w).join("  ·  ")
            }

            Kit.Words {
                width: parent.width
                ui: root.ui
                size: 14
                lineHeight: 1.25
                wrapMode: Text.Wrap
                maximumLineCount: 12
                text: parent.parent.last?.text ?? ""
            }
        }

        Block {
            visible: root.app?.full === true
            ui: root.ui
            title: root.model.tr("What it may do")

            Kit.Words {
                visible: (root.app?.permissions?.length ?? 0) === 0
                width: parent.width
                ui: root.ui
                size: 14
                wrapMode: Text.Wrap
                color: root.ui.dim
                text: root.app?.sandbox === false ? root.model.tr("It can do everything you can, like most programs of a computer.") : root.model.tr("It asks for nothing special.")
            }

            Repeater {
                model: root.app?.permissions ?? []

                Item {
                    id: right

                    required property var modelData
                    readonly property bool care: modelData.level === "care"

                    width: parent.width
                    height: Math.max(22, rightWords.height)

                    Glyph {
                        y: 1
                        ui: root.ui
                        name: ["folder", "network", "camera", "sound", "devices", "screen", "system", "safe"].includes(right.modelData.icon) ? right.modelData.icon : "info"
                        color: right.care ? root.ui.warn : right.modelData.level === "fine" ? root.ui.good : root.ui.text
                    }

                    Kit.Words {
                        id: rightWords

                        x: 30
                        width: parent.width - x
                        ui: root.ui
                        size: 14
                        wrapMode: Text.Wrap
                        text: root.model.tr(right.modelData.text)
                    }
                }
            }
        }

        // For who wants it: the same program from somewhere else
        Block {
            id: others

            readonly property var list: root.app?.sources ?? []

            visible: list.length > 1
            ui: root.ui

            Item {
                width: parent.width
                height: 24

                Kit.Words {
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root.ui
                    size: 16
                    strong: true
                    text: root.model.tr("Other sources")
                }

                Parts.PushButton {
                    anchors.right: parent.right
                    anchors.rightMargin: -8
                    anchors.verticalCenter: parent.verticalCenter
                    ui: root.ui
                    flat: true
                    bare: true
                    glyph: root.allSources ? "chevron-up" : "chevron-down"
                    glyphSize: 12
                    text: root.allSources ? root.model.tr("Show less") : root.model.tr("Show more")
                    onClicked: root.allSources = !root.allSources
                }
            }

            Repeater {
                model: Kit.KeyedRows {
                    objectProp: "source"
                    rows: root.allSources ? others.list : []
                }

                Item {
                    id: source

                    required property var modelData

                    width: parent.width
                    height: 48

                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - get.width - 12
                        spacing: 2

                        Kit.Words {
                            width: parent.width
                            ui: root.ui
                            size: 14
                            text: root.model.sourceName(source.modelData.source) + (source.modelData.best ? `  ·  ${root.model.tr("Best choice")}` : "")
                        }

                        Kit.Words {
                            width: parent.width
                            ui: root.ui
                            color: source.modelData.unsafe || source.modelData.source === "aur" ? root.ui.warn : root.ui.dim
                            text: source.modelData.source === "aur" ? root.model.aurWarning : [source.modelData.version, root.model.sizeText(source.modelData.size), source.modelData.id].filter(w => w).join("  ·  ")
                        }
                    }

                    Parts.PushButton {
                        id: get

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        enabled: !source.modelData.installed && root.now?.busy === false
                        ui: root.ui
                        text: source.modelData.installed ? root.model.tr("Installed") : root.now?.state === "get" ? root.model.tr("Install this one") : root.model.tr("Install this one too")
                        onClicked: root.model.otherSource(source.modelData.source)
                    }
                }
            }
        }

        Block {
            visible: root.app?.full === true && (/^https?:\/\//.test(root.app.homepage ?? "") || released.value !== "" || group.value !== "")
            ui: root.ui
            title: root.model.tr("More information")

            Fact {
                id: released

                name: root.model.tr("Published")
                value: root.model.dateText(root.app?.released ?? 0)
            }
            Fact {
                id: group

                name: root.model.tr("Group")
                value: (root.app?.categories ?? []).join(", ")
            }
            Parts.PushButton {
                visible: /^https?:\/\//.test(root.app?.homepage ?? "")
                ui: root.ui
                glyph: "open"
                text: root.model.tr("Website of the maker")
                onClicked: root.model.openHomepage()
            }
        }
    }
}
