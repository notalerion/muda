// SPDX-License-Identifier: GPL-3.0-or-later
// The store in the look of the nothing style: black, hairlines, names in dots, programs without their colours
// until the pointer is on them. Red only for warnings and what failed.
// model: ../Store.qml, look: ../Look.qml. parts: the pieces of modules/services/nothing, parts/parts: those of the task manager.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import ".." as Store
import "parts" as Parts
import "parts/parts" as Dots

Parts.Skin {
    id: root

    readonly property alias whole: form.whole
    readonly property string page: model.page
    property string place: "home"
    readonly property string placeNow: page === "kind" ? `kind:${model.kind}` : model.places.some(p => p.id === page) ? page : ""
    onPlaceNowChanged: if (placeNow) place = placeNow

    function back(): void {
        if (root.model.canBack)
            root.model.back();
        else
            root.look.frame.askClose();
    }

    Component.onCompleted: {
        if (placeNow)
            place = placeNow;
        form.names.forceActiveFocus();
    }

    function takeKeys(): void {
        const came = !view.activeFocus;
        search.release();
        view.forceActiveFocus();
        if (came && root.page === "search")
            view.item?.first();
    }

    focus: true
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape)
            root.back();
        else if (event.key === Qt.Key_Down)
            root.takeKeys();
        else if (!root.model.key(event, search.focusInput, search.begin))
            return;
        event.accepted = true;
    }

    Connections {
        target: root.model

        function onPageChanged(): void {
            // The last letter deleted leaves the search, but not its field
            if (root.page !== "search" && !search.typing && !form.names.activeFocus)
                root.takeKeys();
        }

        function onQueryChanged(): void {
            if (search.text !== root.model.query)
                search.text = root.model.query;
        }
    }

    Dots.Form {
        id: form

        anchors.fill: parent
        ui: root
        win: root.look.frame
        tr: text => root.model.tr(text)
        entries: [...root.model.places.map(p => ({ id: p.id, word: p.name, mark: p.count ? String(p.count) : "" })), ...root.model.kinds.map(k => ({ id: `kind:${k.id}`, word: k.name }))]
        current: root.place
        headline: [root.model.tr("Store"), root.model.title].filter(Boolean).join(" · ")
        deep: root.model.canBack
        onPicked: id => id.startsWith("kind:") ? root.model.visit("kind", id.slice(5)) : root.model.visit(id, "")
        onEntered: root.takeKeys()
        onSearchAsked: search.focusInput()
        onBackAsked: root.back()

        tools: [
            Dots.Field {
                id: search

                property bool typing: false

                width: 260
                ui: root
                placeholder: root.model.tr("Search")
                Accessible.role: Accessible.EditableText
                Accessible.name: placeholder
                onEdited: value => {
                    typing = true;
                    root.model.search(value);
                    typing = false;
                }
                onAccepted: root.takeKeys()
            },
            Repeater {
                model: ScriptModel {
                    values: root.model.deeds
                }

                Parts.Key {
                    required property string modelData
                    readonly property var deed: root.model.deed(modelData)

                    enabled: deed.enabled
                    ui: root
                    current: deed.main
                    text: deed.text
                    onClicked: root.model.doDeed(modelData)
                }
            }
        ]

        Item {
            id: old

            visible: root.model.tooOld
            width: parent.width
            height: visible ? 48 : 0

            Dots.Words {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - first.width - 12
                ui: root
                text: root.model.tr("Update first, then you can install new programs.")
            }

            Parts.Key {
                id: first

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                ui: root
                text: root.model.tr("Update")
                onClicked: root.model.updateAll()
            }
        }

        Loader {
            id: view

            x: -24
            y: old.height
            width: parent.width + 48
            height: parent.height - y
            focus: true
            sourceComponent: root.page === "home" ? home : root.page === "app" ? app : root.page === "search" || root.page === "kind" ? found : lines
        }

        Component {
            id: home

            Home {
                ui: root
            }
        }

        Component {
            id: app

            AppPage {
                ui: root
            }
        }

        Component {
            id: found

            Store.FoundGrid {
                id: grid

                store: root.model
                leftMargin: 14
                cellWidth: Math.floor((width - 28) / Math.max(1, Math.min(Math.max(1, count), Math.floor((width - 28) / 380))))    // a single row fills the width
                cellHeight: 76
                ScrollBar.vertical: Dots.Bar {
                    ui: root
                }

                delegate: Line {
                    required property string modelData

                    width: grid.cellWidth - 8
                    ui: root
                    ident: modelData
                    onClicked: root.model.visit("app", ident)
                }

                // The words go out only when asked for
                footer: Item {
                    width: grid.width - 28
                    height: visible ? 72 : 0
                    visible: root.model.offersAur

                    Parts.Key {
                        anchors.centerIn: parent
                        ui: root
                        text: root.model.tr("Look among programs made by other users")
                        onClicked: root.model.searchAur()
                    }
                }

                Parts.Nobody {
                    anchors.centerIn: parent
                    ui: root
                    readonly property bool busy: root.model.looking

                    parent: grid
                    visible: grid.count === 0
                    mark: busy ? "..." : "0"
                    says: root.model.emptyText
                }
            }
        }

        Component {
            id: lines

            ListView {
                id: list

                readonly property var m: root.model
                readonly property string kind: root.page

                leftMargin: 10
                topMargin: 4
                currentIndex: -1            // no ring before the arrows are used
                bottomMargin: 16
                clip: true
                focus: true
                boundsBehavior: Flickable.StopAtBounds
                model: ScriptModel {
                    values: list.m.listed
                }
                ScrollBar.vertical: Dots.Bar {
                    ui: root
                }
                footer: Column {
                    width: list.width - 24
                    visible: list.kind === "mine" && list.m.mineAlone.length > 0
                    height: visible ? implicitHeight : 0

                    Dots.Words {
                        width: parent.width
                        topPadding: 28
                        bottomPadding: 8
                        leftPadding: 14
                        ui: root
                        size: 14
                        color: root.dim
                        wrapMode: Text.Wrap
                        text: list.m.aloneText
                        Accessible.role: Accessible.Heading
                    }

                    Repeater {
                        model: list.kind === "mine" ? list.m.mineAlone : []

                        Line {
                            id: alone

                            required property var modelData

                            width: parent?.width ?? 0
                            ui: root
                            ident: modelData.id
                            app: modelData
                            get: false
                            under: list.m.tr("Look at its build file first")
                            onClicked: list.m.visit("app", ident)

                            Parts.Key {
                                ui: root
                                text: list.m.tr("See details")
                                onClicked: list.m.visit("app", alone.ident)
                            }
                        }
                    }
                }

                delegate: Line {
                    id: line

                    required property var modelData
                    readonly property var row: list.m.row(modelData)

                    width: list.width - 24
                    ui: root
                    ident: row.app
                    app: ({ name: row.title, icon: row.icon })
                    get: list.kind === "library"
                    opacity: row.dim ? 0.4 : 1
                    wrong: row.wrong
                    under: row.under
                    onClicked: list.m.useRow(modelData)

                    Parts.Key {
                        visible: list.kind === "library" && list.m.canRemove(line.ident)
                        ui: root
                        text: list.m.tr("Remove")
                        onClicked: list.m.remove(line.ident)
                    }

                    // Twenty dots for how far it is
                    Row {
                        visible: line.row.working && root.width > 560
                        anchors.verticalCenter: parent?.verticalCenter
                        spacing: 4

                        Repeater {
                            model: 20

                            Rectangle {
                                required property int index

                                width: 5
                                height: 5
                                radius: 2.5
                                color: index < Math.round(line.row.part * 20) ? root.text : root.dotOff
                            }
                        }
                    }

                    Parts.Key {
                        visible: line.row.way !== ""
                        ui: root
                        text: line.row.way === "again" ? list.m.tr("Try again") : list.m.tr("Cancel")
                        onClicked: list.m.pressWay(line.modelData)
                    }

                    // Ticked: a full dot
                    Rectangle {
                        visible: list.kind === "mine"
                        anchors.verticalCenter: parent?.verticalCenter
                        width: 20
                        height: 20
                        radius: 10
                        color: "transparent"
                        border.width: 1
                        border.color: line.row.picked ? root.text : root.dim

                        Rectangle {
                            visible: line.row.picked
                            anchors.centerIn: parent
                            width: 12
                            height: 12
                            radius: 6
                            color: root.text
                        }
                    }
                }

                Parts.Nobody {
                    anchors.centerIn: parent
                    ui: root
                    parent: list
                    visible: list.count === 0 && list.m.emptyText !== ""
                    mark: "0"
                    says: list.m.emptyText
                }
            }
        }

        over: [
            Parts.Notice {
                ui: root
                offer: root.model.needsRootCopy ? root.model.tr("Set up") : ""
                onOffered: root.model.rootCopy()
            },
            Script {
                anchors.fill: parent
                ui: root
                onDone: root.takeKeys()
            },
            Parts.Ask {
                anchors.fill: parent
                ui: root
                onDone: root.takeKeys()
            }
        ]
    }
}
