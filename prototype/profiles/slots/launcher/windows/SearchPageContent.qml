// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/startMenu/searchPage/SearchPageContent.qml & SearchResults.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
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
    readonly property var pageResults: root.trimmedQuery !== "" ? settingsPages.search(root.trimmedQuery) : []
    readonly property var filteredResults: {
        if (root.trimmedQuery === "")
            return [];
        const list = root.rawResults;
        if (root.activeFilter === "pinned")
            return list.filter(e => root.pins.has(String(e?.id ?? "")));
        if (root.activeFilter === "settings")
            return root.pageResults;
        return root.activeFilter === "apps" ? list : list.concat(root.pageResults);
    }
    readonly property var selectedEntry: {
        const list = root.filteredResults;
        if (list.length === 0)
            return null;
        const idx = Math.max(0, Math.min(root.currentIndex, list.length - 1));
        return list[idx];
    }
    readonly property bool showPreview: root.width >= 540 && root.selectedEntry !== null

    SettingsPages {
        id: settingsPages

        services: root.services
    }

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
        if (entry.page)
            return String(entry.name);
        if (entry.displayName)
            return String(entry.displayName);
        return Looks.appName(String(entry.id ?? ""), String(entry.name ?? ""));
    }

    function iconOf(entry: var): string {
        const id = String(entry?.id ?? "");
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
            entryPage: String(entry?.page ?? "")
        };
    }

    function syncResultsModel(): void {
        const list = root.filteredResults;
        const nextLen = list.length;
        const curLen = resultsModel.count;
        const common = Math.min(curLen, nextLen);
        for (let i = 0; i < common; i++) {
            const row = root.toRowObject(list[i]);
            const prev = resultsModel.get(i);
            if (prev.entryId !== row.entryId
                || prev.entryPage !== row.entryPage
                || prev.entryName !== row.entryName
                || prev.entryIcon !== row.entryIcon) {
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

    onFilteredResultsChanged: root.syncResultsModel()
    onSearchQueryChanged: {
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
                reuseItems: true
                displaced: null
                currentIndex: root.currentIndex
                model: resultsModel

                delegate: WChoiceButton {
                    id: resultRow

                    required property string entryId
                    required property string entryName
                    required property string entryIcon
                    required property string entryPage
                    required property int index

                    width: resultsList.width
                    checked: resultsList.currentIndex === resultRow.index
                    animateChoiceHighlight: false
                    implicitHeight: resultRow.index === 0 ? 54 : 40
                    horizontalPadding: 10
                    verticalPadding: 6

                    onClicked: root.launchByIdAndPage(resultRow.entryId, resultRow.entryPage)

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
                                    icon: WIcons.guessIconForName(resultRow.entryName)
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
                                visible: resultRow.index === 0
                                Layout.fillWidth: true
                                text: resultRow.entryPage !== "" ? root.services.i18n.tr("Best match · Settings") : root.services.i18n.tr("Best match · App")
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
                                    icon: WIcons.guessIconForName(previewPane.selName)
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
                        text: root.selectedEntry?.page ? root.services.i18n.tr("System settings") : root.services.i18n.tr("App")
                        color: Looks.colors.subfg
                    }

                    WPanelSeparator {
                        Layout.fillWidth: true
                    }

                    WButton {
                        Layout.fillWidth: true
                        implicitHeight: 34
                        horizontalAlignment: Text.AlignLeft
                        icon.name: "open"
                        text: root.services.i18n.tr("Open")
                        onClicked: root.launchCurrent()
                    }

                    WButton {
                        visible: !root.selectedEntry?.page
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
                        visible: !root.selectedEntry?.page
                        Layout.fillWidth: true
                        implicitHeight: 34
                        horizontalAlignment: Text.AlignLeft
                        icon.name: previewPane.isBarPinned ? "pin-off" : "pin"
                        text: previewPane.isBarPinned
                            ? root.services.i18n.tr("Unpin from taskbar")
                            : root.services.i18n.tr("Pin to taskbar")
                        onClicked: root.services.apps.toggleBarPin(previewPane.selId)
                    }

                    Item {
                        Layout.fillHeight: true
                    }
                }
            }
        }
    }
}
