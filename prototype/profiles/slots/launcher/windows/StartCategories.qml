// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/startMenu/startPage/AllAppsGrid.qml & AppCategoryGrid.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../../styles/windows"

ColumnLayout {
    id: root

    required property StartPins pins
    required property Item popupParent
    property int gridColumns: 6
    property var folder: null
    readonly property var services: root.pins.services
    readonly property var entries: root.pins.allEntries

    readonly property var ways: [
        { id: "category", name: root.services.i18n.tr("Category") },
        { id: "grid", name: root.services.i18n.tr("Grid") },
        { id: "list", name: root.services.i18n.tr("List") }
    ]
    readonly property string way: root.services.taskbar?.get("startAll") ?? "category"

    readonly property var newest: {
        const title = root.services.i18n.tr("Recently added");
        return root.pins.newest.length > 0 ? [{ letter: title, name: title, entries: root.pins.newest }] : [];
    }

    readonly property var letters: {
        const groups = [];
        if (root.way === "category")
            return groups;
        for (const entry of root.entries) {
            const first = entry.name.trim().charAt(0).normalize("NFD").charAt(0).toUpperCase();
            const letter = first.toLowerCase() !== first ? first : "#";
            if (groups[groups.length - 1]?.letter !== letter)
                groups.push({ letter: letter, entries: [] });
            groups[groups.length - 1].entries.push(entry);
        }
        return root.newest.concat(groups);
    }

    readonly property var kinds: [
        { name: root.services.i18n.tr("Games"), words: /^Game$/ },
        { name: root.services.i18n.tr("Developer Tools"), words: /^(Development|IDE)$/ },
        { name: root.services.i18n.tr("Social"), words: /^(InstantMessaging|Chat|IRCClient|Telephony|VideoConference)$/ },
        { name: root.services.i18n.tr("Creativity"), words: /^(Graphics|AudioVideoEditing|Sequencer|Midi)$/ },
        { name: root.services.i18n.tr("Entertainment"), words: /^(AudioVideo|Audio|Video|Player|TV)$/ },
        { name: root.services.i18n.tr("Productivity"), words: /^(Office|WebBrowser|Email|Calendar|Network)$/ },
        { name: root.services.i18n.tr("Education"), words: /^(Education|Science)$/ },
        { name: root.services.i18n.tr("Utilities & Tools"), words: /^(Utility|System|Settings)$/ },
        { name: root.services.i18n.tr("Other"), words: /.*/ }
    ]
    readonly property var categories: {
        if (root.way !== "category")
            return [];
        const groups = root.kinds.map(kind => ({ name: kind.name, entries: [] }));
        for (const entry of root.entries) {
            const words = root.pins.isSettings(entry) ? ["Settings"] : entry.categories;
            const at = root.kinds.findIndex(kind => words.some(w => kind.words.test(w)));
            groups[at < 0 ? groups.length - 1 : at].entries.push(entry);
        }
        return root.newest.concat(groups.filter(g => g.entries.length > 0));
    }

    signal leave

    function openFolder(category: var): void {
        root.folder = category;
        const p = folderPopupLoader.item as Popup;
        if (p)
            p.open();
    }

    function closeFolder(): void {
        const p = folderPopupLoader.item as Popup;
        if (p && p.visible)
            p.close();
        else
            root.folder = null;
    }

    spacing: 13

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 32
        Layout.rightMargin: 32

        WText {
            Layout.fillWidth: true
            text: root.services.i18n.tr("All")
            font.pixelSize: Looks.font.pixelSize.large
            font.weight: Looks.font.weight.strong
        }

        WBorderlessButton {
            id: wayButton

            implicitHeight: 28
            implicitWidth: wayRow.implicitWidth + 20
            onClicked: wayMenu.open()

            contentItem: Item {
                Row {
                    id: wayRow

                    anchors.centerIn: parent
                    spacing: 8

                    WText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.services.i18n.tr("View: %1").arg(root.ways.find(w => w.id === root.way)?.name ?? "")
                    }

                    FluentIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "chevron-down"
                        implicitSize: 12
                    }
                }
            }

            WMenuLoader {
                id: wayMenu

                fromRight: true
                rows: () => root.ways.map(w => ({ text: w.name, checked: w.id === root.way, run: () => root.services.taskbar?.set("startAll", w.id) }))
            }
        }
    }

    Repeater {
        model: root.letters

        ColumnLayout {
            id: part

            required property var modelData

            Layout.fillWidth: true
            Layout.topMargin: -9
            spacing: 0

            WText {
                Layout.leftMargin: 32
                Layout.preferredHeight: 36
                text: part.modelData.letter
                font.weight: Looks.font.weight.strong
                verticalAlignment: Text.AlignVCenter
            }

            GridLayout {
                Layout.fillWidth: true
                Layout.leftMargin: root.way === "list" ? 22 : 0
                Layout.rightMargin: root.way === "list" ? 22 : 0
                columns: root.way === "list" ? 1 : root.gridColumns
                columnSpacing: 0
                rowSpacing: 0
                uniformCellWidths: true

                Repeater {
                    model: part.modelData.entries

                    StartAppButton {
                        required property var modelData

                        Layout.fillWidth: true
                        inRow: root.way === "list"
                        appEntry: modelData
                        pins: root.pins
                        onLeave: root.leave()
                    }
                }

                Repeater {
                    model: root.way === "list" ? 0 : Math.max(0, root.gridColumns - part.modelData.entries.length)

                    Item {
                        Layout.fillWidth: true
                    }
                }
            }
        }
    }

    GridLayout {
        visible: root.way === "category"
        Layout.leftMargin: 32
        columns: 3
        columnSpacing: 21
        rowSpacing: 12

        Repeater {
            model: root.categories

            ColumnLayout {
                id: card

                required property var modelData
                readonly property bool more: card.modelData.entries.length > 4

                spacing: 4

                Rectangle {
                    implicitWidth: 156
                    implicitHeight: 156
                    radius: Looks.radius.large
                    color: Looks.colors.bg1
                    border.width: 1
                    border.color: Looks.colors.bgPanelSeparator

                    Grid {
                        x: 10
                        y: 10
                        columns: 2

                        Repeater {
                            model: card.modelData.entries.slice(0, card.more ? 3 : 4)

                            SmallButton {
                                id: appButton

                                required property var modelData

                                onClicked: {
                                    root.services.apps.launch(appButton.modelData.id);
                                    root.leave();
                                }

                                contentItem: Item {
                                    WAppIcon {
                                        anchors.centerIn: parent
                                        iconName: root.services.apps.iconFor(appButton.modelData.id)
                                        implicitSize: 32
                                        tryCustomIcon: false
                                    }

                                    NewMark {
                                        visible: root.services.apps.isNew(appButton.modelData.id)
                                        wordless: true
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                    }
                                }

                                Loader {
                                    active: appButton.shouldShowTooltip

                                    sourceComponent: WToolTip {
                                        text: [appButton.modelData.name, root.services.twice.wordOf(appButton.modelData.id)].filter(Boolean).join(" · ")
                                        extraVisibleCondition: appButton.shouldShowTooltip
                                    }
                                }
                            }
                        }

                        SmallButton {
                            visible: card.more
                            onClicked: root.openFolder(card.modelData)

                            contentItem: Item {
                                Grid {
                                    anchors.centerIn: parent
                                    columns: 2
                                    spacing: 2

                                    Repeater {
                                        model: card.more ? card.modelData.entries.slice(3, 7) : []

                                        WAppIcon {
                                            required property var modelData

                                            iconName: root.services.apps.iconFor(modelData.id)
                                            implicitSize: 16
                                            tryCustomIcon: false
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                WButton {
                    Layout.fillWidth: true
                    implicitHeight: 32
                    onClicked: root.openFolder(card.modelData)

                    contentItem: WText {
                        text: card.modelData.name
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    Loader {
        id: folderPopupLoader

        active: root.folder !== null

        sourceComponent: Popup {
            id: folderPopup

            parent: root.popupParent
            anchors.centerIn: parent
            width: 448
            height: 376
            padding: 1
            focus: true
            Component.onCompleted: open()
            onClosed: root.folder = null

            enter: Transition {
                NumberAnimation { property: "scale"; from: 0.5; to: 1; duration: Motion.time(250); easing.type: Easing.OutCubic }
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.fading(150) }
            }
            exit: Transition {
                Move { property: "scale"; to: 0.5; duration: Motion.menuOut; curve: Motion.exit }
                NumberAnimation { property: "opacity"; to: 0; duration: Motion.menuOut }
            }

            background: Rectangle {
                radius: Looks.radius.large
                color: Looks.colors.bg1Base
                border.width: 1
                border.color: Looks.colors.bg2Border
            }

            contentItem: ColumnLayout {
                spacing: 20

                WText {
                    Layout.fillWidth: true
                    Layout.topMargin: 32
                    text: String(root.folder?.name ?? "")
                    font.pixelSize: Looks.font.pixelSize.xlarger
                    font.weight: Looks.font.weight.strong
                    horizontalAlignment: Text.AlignHCenter
                }

                GridView {
                    id: folderGrid

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.leftMargin: 31
                    Layout.rightMargin: 31
                    Layout.bottomMargin: 20
                    cellWidth: 96
                    cellHeight: 52 + 2 * Looks.text(16)
                    clip: true
                    reuseItems: true
                    boundsBehavior: Flickable.DragOverBounds
                    ScrollBar.vertical: WScrollBar {}
                    model: folderPopup.visible ? (root.folder?.entries ?? []) : []

                    delegate: StartAppButton {
                        required property var modelData

                        appEntry: modelData
                        pins: root.pins
                        onLeave: root.leave()
                    }
                }
            }
        }
    }

    component SmallButton: WButton {
        implicitWidth: 68
        implicitHeight: 68
    }
}
