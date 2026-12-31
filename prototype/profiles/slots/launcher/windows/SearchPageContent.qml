// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/startMenu/searchPage/SearchPageContent.qml & SearchResults.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQml
import Quickshell
import "../../../styles/windows"

BodyRectangle {
    id: root

    required property var services
    required property var bus
    required property string screenName
    required property string searchQuery
    required property StartPins pins
    property int currentIndex: 0
    property string activeFilter: "all"

    signal clearSearch()

    readonly property string trimmedQuery: root.searchQuery.trim()
    readonly property var rawResults: root.trimmedQuery !== "" ? (root.services.apps.search(root.trimmedQuery) ?? []) : []
    readonly property var pageResults: root.trimmedQuery !== "" ? (root.services.pages?.search(root.trimmedQuery) ?? []) : []
    readonly property string answer: root.services.search?.answer ?? ""
    readonly property string sumNote: {
        const day = root.answer !== "" ? root.services.search.ratesOf(root.trimmedQuery) : "";
        return day === "" ? "" : root.services.i18n.tr("Rates of %1").arg(day);
    }
    readonly property var sums: root.answer !== "" ? [{ id: "muda-sum", name: root.answer, sum: root.sumNote || root.trimmedQuery }] : []
    readonly property var filteredResults: {
        if (root.trimmedQuery === "")
            return [];
        const list = root.rawResults;
        if (root.activeFilter === "pinned")
            return list.filter(e => root.pins.has(String(e?.id ?? "")));
        if (root.activeFilter === "settings")
            return root.pageResults;
        if (root.activeFilter === "apps")
            return list;
        const most = root.activeFilter === "files" ? 60 : 6;
        const names = (root.finder?.names ?? []).slice(0, most).map(f => ({ id: f.path, file: f, group: "files" }));
        const texts = (root.finder?.texts ?? []).slice(0, most).map(f => ({ id: f.path, file: f, group: "inside" }));
        const files = names.concat(texts);
        return root.activeFilter === "files" ? files : root.sums.concat(list, root.pageResults, files);
    }
    readonly property var finder: root.services.search?.available ? root.services.search : null
    readonly property var selectedEntry: {
        const list = root.filteredResults;
        if (list.length === 0)
            return null;
        const idx = Math.max(0, Math.min(root.currentIndex, list.length - 1));
        return list[idx];
    }
    readonly property bool showPreview: root.width >= 540 && root.selectedEntry !== null

    ListModel {
        id: resultsModel
    }

    function reset(): void {
        root.currentIndex = 0;
        root.activeFilter = "all";
        resultsList.contentY = 0;
    }

    function nameOf(entry: var): string {
        if (!entry)
            return "";
        if (entry.file)
            return String(entry.file.name);
        if (entry.page || entry.sum)
            return String(entry.name);
        if (entry.displayName)
            return String(entry.displayName);
        return Looks.appName(String(entry.id ?? ""), String(entry.name ?? ""));
    }

    function iconOf(entry: var): string {
        const id = String(entry?.id ?? "");
        if (entry?.sum)
            return "";
        if (entry?.file)
            return String(root.services.apps.iconForAny(root.finder?.icons(entry.file) ?? []));
        if (entry?.iconPath)
            return String(entry.iconPath);
        if (entry?.iconSource)
            return String(entry.iconSource);
        return String(root.services.apps.iconFor(id) || id);
    }

    function toRowObject(entry: var): var {
        return {
            entryId: String(entry?.id ?? ""),
            entryName: root.nameOf(entry),
            entryIcon: root.iconOf(entry),
            entryPage: String(entry?.page ?? ""),
            entryGroup: String(entry?.group ?? (entry?.sum ? "sum" : entry?.page ? "settings" : "apps")),
            entryNote: entry?.sum ? `${entry.sum} · ${root.services.i18n.tr("Enter copies the answer")}` : entry?.file ? String(entry.file.line || root.finder?.place(entry.file) || "") : ""
        };
    }

    function syncResultsModel(): void {
        const list = root.filteredResults;
        // Rows that change their group leave shadows in the list, so those start anew
        for (let i = 0; i < Math.min(resultsModel.count, list.length); i++) {
            if (resultsModel.get(i).entryGroup !== root.toRowObject(list[i]).entryGroup) {
                resultsList.model = null;
                resultsModel.clear();
                resultsList.model = resultsModel;
                break;
            }
        }
        const nextLen = list.length;
        const curLen = resultsModel.count;
        const common = Math.min(curLen, nextLen);
        for (let i = 0; i < common; i++) {
            const row = root.toRowObject(list[i]);
            const prev = resultsModel.get(i);
            if (prev.entryId !== row.entryId
                || prev.entryPage !== row.entryPage
                || prev.entryName !== row.entryName
                || prev.entryIcon !== row.entryIcon
                || prev.entryGroup !== row.entryGroup
                || prev.entryNote !== row.entryNote) {
                resultsModel.set(i, row);
            }
        }
        if (curLen > nextLen) {
            resultsModel.remove(nextLen, curLen - nextLen);
        } else {
            for (let i = curLen; i < nextLen; i++)
                resultsModel.append(root.toRowObject(list[i]));
        }
    }

    function launchByIdAndPage(id: string, page: string): void {
        if (id === "")
            return;
        if (page !== "")
            root.services.session.openSettings(page);
        else
            root.services.apps.launch(id);
        root.bus.close("launcher", root.screenName);
    }

    function launchEntry(entry: var): void {
        if (!entry || !entry.id)
            return;
        if (entry.sum) {
            root.services.search.copyAnswer();
            root.bus.close("launcher", root.screenName);
            return;
        }
        if (entry.file) {
            root.finder?.open(entry.file);
            root.bus.close("launcher", root.screenName);
            return;
        }
        root.launchByIdAndPage(String(entry.id), String(entry.page ?? ""));
    }

    function launchCurrent(): void {
        root.launchEntry(root.selectedEntry);
    }

    function moveSelection(delta: int): void {
        const count = root.filteredResults.length;
        if (count === 0) {
            root.currentIndex = 0;
            return;
        }
        root.currentIndex = Math.max(0, Math.min(count - 1, root.currentIndex + delta));
        resultsList.positionViewAtIndex(root.currentIndex, ListView.Contain);
    }

    // The names of the files are read when typing starts and forgotten when it ends
    readonly property bool searching: root.trimmedQuery !== "" && root.visible
    onSearchingChanged: {
        if (root.searching)
            root.services.search?.begin();
        else
            root.services.search?.end();
    }
    Component.onDestruction: if (root.searching) root.services.search?.end()

    function find(): void {
        root.services.search?.ask(root.trimmedQuery);
        root.services.search?.wonder(root.trimmedQuery);
    }

    // What was typed before this page was there
    Component.onCompleted: root.find()
    onFilteredResultsChanged: root.syncResultsModel()
    onTrimmedQueryChanged: {
        root.find();
        root.currentIndex = 0;
        resultsList.contentY = 0;
    }
    onActiveFilterChanged: {
        root.currentIndex = 0;
        resultsList.contentY = 0;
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

        // Filter strip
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
                    { id: "all", label: root.services.i18n.tr("All") },
                    { id: "apps", label: root.services.i18n.tr("Apps") },
                    ...(root.finder ? [{ id: "files", label: root.services.i18n.tr("Files") }] : []),
                    { id: "settings", label: root.services.i18n.tr("Settings") },
                    { id: "pinned", label: root.services.i18n.tr("Pinned") }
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

        // Kind and age, for files only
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
                text: root.services.i18n.tr("Looking inside files…")
                color: Looks.colors.subfg
                elide: Text.ElideRight
            }
        }

        // Results + preview split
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
                reuseItems: false // with sections, reused rows stay visible below new ones
                displaced: null
                model: resultsModel
                section.property: "entryGroup"
                section.delegate: Item {
                    id: groupHead

                    required property string section
                    readonly property bool shown: groupHead.section === "files" || groupHead.section === "inside"

                    width: resultsList.width
                    height: groupHead.shown ? 32 : 0

                    WText {
                        visible: groupHead.shown
                        anchors {
                            left: parent.left
                            leftMargin: 10
                            bottom: parent.bottom
                            bottomMargin: 6
                        }
                        text: groupHead.section === "inside" ? root.services.i18n.tr("Found inside files") : root.services.i18n.tr("Files and folders")
                        font.weight: Looks.font.weight.strong
                    }
                }

                delegate: WChoiceButton {
                    id: resultRow

                    required property string entryId
                    required property string entryName
                    required property string entryIcon
                    required property string entryPage
                    required property string entryGroup
                    required property string entryNote
                    required property int index
                    readonly property bool best: resultRow.index === 0 && resultRow.entryNote === ""

                    width: resultsList.width
                    checked: root.currentIndex === resultRow.index
                    animateChoiceHighlight: false
                    implicitHeight: resultRow.index === 0 || resultRow.entryNote !== "" ? 54 : 40
                    horizontalPadding: 10
                    verticalPadding: 6

                    onClicked: root.launchEntry(root.filteredResults[resultRow.index])
                    altAction: () => {
                        if (resultRow.entryGroup !== "apps")
                            return;
                        root.currentIndex = resultRow.index;
                        rowMenu.active = true;
                        (rowMenu.item as AppMenu)?.popup();
                    }

                    Loader {
                        id: rowMenu

                        active: false
                        sourceComponent: AppMenu {
                            appId: resultRow.entryId
                            services: root.services
                            pins: root.pins
                            onClosed: Qt.callLater(() => rowMenu.active = false)
                            onLeft: root.bus.close("launcher", root.screenName)
                        }
                    }

                    contentItem: RowLayout {
                        spacing: 10

                        Item {
                            implicitWidth: resultRow.index === 0 ? 28 : 22
                            implicitHeight: resultRow.index === 0 ? 28 : 22

                            WAppIcon {
                                id: resultIcon

                                anchors.centerIn: parent
                                iconName: resultRow.entryIcon
                                implicitSize: resultRow.index === 0 ? 28 : 22
                                tryCustomIcon: false
                            }

                            Loader {
                                anchors.fill: parent
                                active: resultIcon.source.toString() === ""

                                sourceComponent: FluentIcon {
                                    anchors.centerIn: parent
                                    icon: resultRow.entryGroup === "sum" ? "calculator" : WIcons.guessIconForName(resultRow.entryName)
                                    implicitSize: resultRow.index === 0 ? 22 : 18
                                    color: Looks.colors.accent
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            WText {
                                Layout.fillWidth: true
                                text: resultRow.entryName
                                elide: Text.ElideRight
                                font.pixelSize: Looks.font.pixelSize.large
                                font.weight: resultRow.index === 0 ? Looks.font.weight.strong : Looks.font.weight.regular
                            }

                            WText {
                                visible: resultRow.best || resultRow.entryNote !== ""
                                Layout.fillWidth: true
                                text: resultRow.entryNote !== "" ? resultRow.entryNote : resultRow.entryPage !== "" ? root.services.i18n.tr("Best match · Settings") : root.services.i18n.tr("Best match · App")
                                color: Looks.colors.subfg
                                elide: Text.ElideRight
                            }
                        }

                        WBorderlessButton {
                            visible: !resultRow.checked && root.showPreview
                            implicitWidth: 28
                            implicitHeight: 28
                            onClicked: root.currentIndex = resultRow.index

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

                WText {
                    visible: root.filteredResults.length === 0
                    anchors.centerIn: parent
                    text: root.services.i18n.tr("No results found")
                    color: Looks.colors.subfg
                    font.pixelSize: Looks.font.pixelSize.large
                }
            }

            // Right preview pane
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

                readonly property string selId: String(root.selectedEntry?.id ?? "")
                readonly property string selName: root.nameOf(root.selectedEntry)
                readonly property string selIcon: root.selectedEntry ? root.iconOf(root.selectedEntry) : ""
                readonly property var file: root.selectedEntry?.file ?? null
                readonly property bool isStartPinned: root.pins.has(previewPane.selId)
                readonly property bool isBarPinned: root.pins.isBarPinned(previewPane.selId)

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 12

                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 8
                        implicitWidth: 56
                        implicitHeight: 56

                        WAppIcon {
                            id: previewIcon

                            anchors.centerIn: parent
                            iconName: previewPane.selIcon
                            implicitSize: 56
                            tryCustomIcon: false
                        }

                        Loader {
                            anchors.fill: parent
                            active: previewIcon.source.toString() === ""

                            sourceComponent: Rectangle {
                                radius: Looks.radius.large
                                color: Looks.colors.bg2

                                FluentIcon {
                                    anchors.centerIn: parent
                                    icon: root.selectedEntry?.sum ? "calculator" : WIcons.guessIconForName(previewPane.selName)
                                    implicitSize: 32
                                    color: Looks.colors.accent
                                }
                            }
                        }
                    }

                    WText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        text: previewPane.selName
                        font.pixelSize: Looks.font.pixelSize.xlarger
                        font.weight: Looks.font.weight.strong
                    }

                    WText {
                        Layout.alignment: Qt.AlignHCenter
                        text: previewPane.file ? root.whenOf(previewPane.file) : root.selectedEntry?.sum ? root.selectedEntry.sum : root.selectedEntry?.page ? root.services.i18n.tr("System settings") : root.services.i18n.tr("App")
                        color: Looks.colors.subfg
                    }

                    WPanelSeparator {
                        Layout.fillWidth: true
                    }

                    WButton {
                        Layout.fillWidth: true
                        implicitHeight: 34
                        horizontalAlignment: Text.AlignLeft
                        icon.name: root.selectedEntry?.sum ? "clipboard" : "open"
                        text: root.selectedEntry?.sum ? root.services.i18n.tr("Copy") : root.services.i18n.tr("Open")
                        onClicked: root.launchCurrent()
                    }

                    WButton {
                        visible: !root.selectedEntry?.page && !root.selectedEntry?.sum && !previewPane.file
                        Layout.fillWidth: true
                        implicitHeight: 34
                        horizontalAlignment: Text.AlignLeft
                        icon.name: previewPane.isStartPinned ? "pin-off" : "pin"
                        text: previewPane.isStartPinned
                            ? root.services.i18n.tr("Unpin from Start")
                            : root.services.i18n.tr("Pin to Start")
                        onClicked: root.pins.toggle(previewPane.selId)
                    }

                    WButton {
                        visible: !root.selectedEntry?.page && !root.selectedEntry?.sum && !previewPane.file
                        Layout.fillWidth: true
                        implicitHeight: 34
                        horizontalAlignment: Text.AlignLeft
                        icon.name: previewPane.isBarPinned ? "pin-off" : "pin"
                        text: previewPane.isBarPinned
                            ? root.services.i18n.tr("Unpin from taskbar")
                            : root.services.i18n.tr("Pin to taskbar")
                        onClicked: root.services.apps.toggleBarPin(previewPane.selId)
                    }

                    WButton {
                        visible: previewPane.file !== null
                        Layout.fillWidth: true
                        implicitHeight: 34
                        horizontalAlignment: Text.AlignLeft
                        icon.name: "folder"
                        text: root.services.i18n.tr("Open file location")
                        onClicked: {
                            root.finder?.show(previewPane.file);
                            root.bus.close("launcher", root.screenName);
                        }
                    }

                    WButton {
                        visible: previewPane.file !== null
                        Layout.fillWidth: true
                        implicitHeight: 34
                        horizontalAlignment: Text.AlignLeft
                        icon.name: "clipboard"
                        text: root.services.i18n.tr("Copy as path")
                        onClicked: Quickshell.clipboardText = previewPane.file.path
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

    function whenOf(file: var): string {
        const size = file.dir ? "" : ` · ${Qt.locale().formattedDataSize(file.size, 1)}`;
        return new Date(file.time).toLocaleDateString(Qt.locale(), Locale.ShortFormat) + size;
    }

    // A pill that opens a list
    component FilePick: WBorderedButton {
        id: pick

        property var names: []
        property int chosen: 0

        signal picked(index: int)

        radius: height / 2
        implicitHeight: 28
        implicitWidth: pickRow.implicitWidth + 24
        checked: pick.chosen > 0
        onClicked: pickMenu.active = true

        contentItem: Item {
            Row {
                id: pickRow

                anchors.centerIn: parent
                spacing: 8

                WText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.services.i18n.tr(pick.names[pick.chosen] ?? "")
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

        Loader {
            id: pickMenu

            active: false
            sourceComponent: WMenu {
                id: list

                y: pick.height
                downDirection: true
                Component.onCompleted: open()
                onClosed: pickMenu.active = false

                Instantiator {
                    model: pick.names
                    onObjectAdded: (index, item) => list.insertItem(index, item)
                    onObjectRemoved: (index, item) => list.removeItem(item)
                    delegate: WMenuItem {
                        required property string modelData
                        required property int index

                        text: root.services.i18n.tr(modelData)
                        onTriggered: pick.picked(index)
                    }
                }
            }
        }
    }
}
