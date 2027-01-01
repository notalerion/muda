// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/startMenu/searchPage/SearchPageContent.qml & SearchResults.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.pieces
import "../../../styles/windows"

BodyRectangle {
    id: root

    required property string searchQuery
    required property StartPins pins
    property string activeFilter: "all"

    readonly property var services: root.pins.services
    readonly property var finder: hits.finder
    readonly property var wanted: ({
        all: () => true,
        apps: r => r.group === "apps",
        files: r => r.file !== undefined,
        settings: r => r.group === "settings",
        pinned: r => r.group === "apps" && root.pins.has(r.id)
    })
    readonly property var results: hits.rows.filter(root.wanted[root.activeFilter])
    readonly property var selected: choice.current
    readonly property bool showPreview: root.width >= 540 && root.selected !== null
    readonly property var deeds: root.showPreview ? root.deedsOf(root.selected) : []

    signal clearSearch
    signal leave

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    function whenOf(file: var): string {
        const size = file.dir ? "" : ` · ${Size.words(file.size)}`;
        return new Date(file.time).toLocaleDateString(Qt.locale(), Locale.ShortFormat) + size;
    }

    function signOf(row: var): string {
        return row?.group === "power" ? "arrow-sync" : "calculator";
    }

    function aboutOf(row: var): string {
        return ({
            sum: row.about,
            apps: row.near === "closed" ? row.note : [root.tr("App"), row.note].filter(Boolean).join(" · "),
            settings: root.tr("System settings"),
            power: root.tr("Power")
        })[row.group] ?? root.whenOf(row.file);
    }

    function deedsOf(result: var): var {
        if (!result)
            return [];
        const open = { text: root.tr("Open"), sign: "open", leaves: true, run: result.run };
        const more = ({
            sum: () => [{ text: root.tr("Copy"), sign: "clipboard", leaves: true, run: result.run }],
            settings: () => [open],
            power: () => [{ text: root.tr("Restart"), sign: "arrow-sync", leaves: true, run: result.run }],
            apps: () => [open, ...root.pins.menu(result.id).filter(e => ["favourite", "bar"].includes(e.id))]
        })[result.group];
        return more ? more() : [
            open,
            { text: root.tr("Open file location"), sign: "folder", leaves: true, run: () => root.finder.show(result.file) },
            { text: root.tr("Copy as path"), sign: "clipboard", run: () => Quickshell.clipboardText = result.file.path }
        ];
    }

    function press(deed: var): void {
        deed.run();
        if (deed.leaves)
            root.leave();
    }

    function launchCurrent(): void {
        if (root.selected)
            root.press({ run: root.selected.run, leaves: true });
    }

    function moveSelection(by: int): void {
        choice.step(by);
        resultsList.positionViewAtIndex(choice.at, ListView.Contain);
    }

    function toTop(): void {
        choice.best();
        resultsList.contentY = 0;
    }

    onActiveFilterChanged: root.toTop()

    Hits {
        id: hits

        services: root.services
        typed: root.searchQuery
        shown: root.visible
        most: root.activeFilter === "files" ? ({}) : ({ files: 6, inside: 6 })
        onWordsChanged: root.toTop()
    }

    RowChoice {
        id: choice

        rows: root.results
    }

    ColumnLayout {
        anchors {
            fill: parent
            leftMargin: 20
            rightMargin: 20
            topMargin: 8
            bottomMargin: 16
        }
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            WPanelIconButton {
                implicitWidth: 32
                implicitHeight: 32
                iconSize: 18
                iconName: "arrow-left"
                onClicked: root.clearSearch()
            }

            Repeater {
                model: [
                    { id: "all", label: root.tr("All") },
                    { id: "apps", label: root.tr("Apps") },
                    ...(root.finder ? [{ id: "files", label: root.tr("Files") }] : []),
                    { id: "settings", label: root.tr("Settings") },
                    { id: "pinned", label: root.tr("Pinned") }
                ]

                WBorderedButton {
                    id: filterBtn

                    required property var modelData

                    checked: root.activeFilter === filterBtn.modelData.id
                    radius: height / 2
                    implicitHeight: 30
                    implicitWidth: filterLabel.implicitWidth + 24
                    onClicked: root.activeFilter = filterBtn.modelData.id

                    contentItem: Item {
                        WText {
                            id: filterLabel

                            anchors.centerIn: parent
                            text: filterBtn.modelData.label
                            color: filterBtn.fgColor
                            font.pixelSize: Looks.font.pixelSize.large
                        }
                    }
                }
            }

            Item {
                Layout.fillWidth: true
            }
        }

        RowLayout {
            visible: root.activeFilter === "files" && root.finder !== null
            Layout.fillWidth: true
            Layout.leftMargin: 38
            spacing: 6

            FilePick {
                names: root.finder?.kindNames ?? []
                chosen: Math.max(0, (root.finder?.kinds ?? []).indexOf(root.finder?.kind ?? ""))
                onPicked: index => root.finder.kind = root.finder.kinds[index]
            }

            FilePick {
                names: root.finder?.ageNames ?? []
                chosen: Math.max(0, (root.finder?.ages ?? []).indexOf(root.finder?.since ?? 0))
                onPicked: index => root.finder.since = root.finder.ages[index]
            }

            WText {
                Layout.fillWidth: true
                visible: root.finder?.busy ?? false
                text: root.tr("Looking inside files…")
                color: Looks.colors.subfg
                elide: Text.ElideRight
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 14

            WListView {
                id: resultsList

                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 4
                displaced: null
                model: KeyedRows {
                    objectProp: "key"
                    rows: root.results
                }

                delegate: Column {
                    id: entry

                    required property var modelData
                    required property int index
                    readonly property string group: entry.modelData.group

                    WText {
                        visible: ["files", "inside"].includes(entry.group) && root.results[entry.index - 1]?.group !== entry.group
                        height: 32
                        leftPadding: 10
                        bottomPadding: 6
                        verticalAlignment: Text.AlignBottom
                        text: entry.group === "inside" ? root.tr("Found inside files") : root.tr("Files and folders")
                        font.weight: Looks.font.weight.strong
                    }

                    WChoiceButton {
                        id: resultRow

                        readonly property var modelData: entry.modelData
                        readonly property int index: entry.index
                        readonly property string group: entry.group
                        readonly property string note: resultRow.modelData.note ?? ""
                        readonly property bool first: resultRow.index === 0

                        width: resultsList.width
                        checked: choice.at === resultRow.index
                        animateChoiceHighlight: false
                        implicitHeight: resultRow.first || resultRow.note !== "" ? 54 : 40
                        horizontalPadding: 10
                        verticalPadding: 6

                        onClicked: root.press({ run: resultRow.modelData.run, leaves: true })
                        altAction: () => {
                            if (resultRow.group !== "apps")
                                return;
                            choice.choose(resultRow.index);
                            rowMenu.popup();
                        }

                        WMenuLoader {
                            id: rowMenu

                            rows: () => root.pins.menu(resultRow.modelData.id)
                            onLeave: root.leave()
                        }

                        contentItem: RowLayout {
                            spacing: 10

                            Picture {
                                picture: hits.pictureOf(resultRow.modelData)
                                sign: root.signOf(resultRow.modelData)
                                size: resultRow.first ? 28 : 22
                                signSize: resultRow.first ? 22 : 18
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 1

                                WText {
                                    Layout.fillWidth: true
                                    text: resultRow.modelData.name
                                    elide: Text.ElideRight
                                    font.pixelSize: Looks.font.pixelSize.large
                                    font.weight: resultRow.first ? Looks.font.weight.strong : Looks.font.weight.regular
                                }

                                WText {
                                    visible: resultRow.first || resultRow.note !== ""
                                    Layout.fillWidth: true
                                    text: resultRow.note !== "" ? resultRow.note : resultRow.group === "settings" ? root.tr("Best match · Settings") : root.tr("Best match · App")
                                    color: Looks.colors.subfg
                                    elide: Text.ElideRight
                                }
                            }

                            NewMark {
                                visible: resultRow.group === "apps" && root.services.apps.isNew(resultRow.modelData.id)
                            }

                            WBorderlessButton {
                                visible: !resultRow.checked && root.showPreview
                                implicitWidth: 28
                                implicitHeight: 28
                                onClicked: choice.choose(resultRow.index)

                                contentItem: Item {
                                    FluentIcon {
                                        anchors.centerIn: parent
                                        icon: "chevron-right"
                                        implicitSize: 12
                                    }
                                }
                            }
                        }
                    }
                }

                WText {
                    visible: root.results.length === 0
                    anchors.centerIn: parent
                    text: root.tr("No results found")
                    color: Looks.colors.subfg
                    font.pixelSize: Looks.font.pixelSize.large
                }
            }

            Rectangle {
                id: previewPane

                visible: root.showPreview
                Layout.preferredWidth: Math.min(280, Math.round(root.width * 0.42))
                Layout.fillHeight: true
                color: Looks.colors.bg1
                radius: Looks.radius.large
                border {
                    width: 1
                    color: Looks.colors.bg1Border
                }

                readonly property var file: root.selected?.file ?? null

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 12

                    Picture {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 8
                        picture: root.selected ? hits.pictureOf(root.selected) : ""
                        sign: root.signOf(root.selected)
                        size: 56
                        signSize: 32
                        plate: true
                    }

                    WText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        text: root.selected?.name ?? ""
                        font.pixelSize: Looks.font.pixelSize.xlarger
                        font.weight: Looks.font.weight.strong
                    }

                    WText {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.selected ? root.aboutOf(root.selected) : ""
                        color: Looks.colors.subfg
                    }

                    WPanelSeparator {
                        Layout.fillWidth: true
                    }

                    Repeater {
                        model: root.deeds.length

                        WButton {
                            id: deed

                            required property int index
                            readonly property var entry: root.deeds[deed.index] ?? null

                            Layout.fillWidth: true
                            implicitHeight: 34
                            horizontalAlignment: Text.AlignLeft
                            icon.name: deed.entry?.sign ?? ""
                            text: deed.entry?.text ?? ""
                            onClicked: root.press(deed.entry)
                        }
                    }

                    WText {
                        visible: String(previewPane.file?.line ?? "") !== ""
                        Layout.fillWidth: true
                        text: previewPane.file?.line ?? ""
                        color: Looks.colors.subfg
                        wrapMode: Text.Wrap
                        maximumLineCount: 5
                        elide: Text.ElideRight
                    }

                    Item {
                        Layout.fillHeight: true
                    }
                }
            }
        }
    }

    component FilePick: WBorderedButton {
        id: pick

        property var names: []
        property int chosen: 0

        signal picked(index: int)

        radius: height / 2
        implicitHeight: 28
        implicitWidth: pickRow.implicitWidth + 24
        checked: pick.chosen > 0
        onClicked: pickMenu.open()

        contentItem: Item {
            Row {
                id: pickRow

                anchors.centerIn: parent
                spacing: 8

                WText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.tr(pick.names[pick.chosen] ?? "")
                    color: pick.fgColor
                }

                FluentIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "chevron-down"
                    implicitSize: 12
                    color: pick.fgColor
                }
            }
        }

        WMenuLoader {
            id: pickMenu

            rows: () => pick.names.map((name, i) => ({ text: root.tr(name), run: () => pick.picked(i) }))
        }
    }

    component Picture: Item {
        id: sign

        property string picture: ""
        property string sign: "calculator"
        property int size: 22
        property int signSize: 18
        property bool plate: false

        implicitWidth: sign.size
        implicitHeight: sign.size

        WAppIcon {
            iconName: sign.picture
            implicitSize: sign.size
            tryCustomIcon: false
        }

        Rectangle {
            visible: sign.picture === ""
            anchors.fill: parent
            radius: Looks.radius.large
            color: sign.plate ? Looks.colors.bg2 : "transparent"

            FluentIcon {
                anchors.centerIn: parent
                icon: sign.sign
                implicitSize: sign.signSize
                color: Looks.colors.accent
            }
        }
    }
}
