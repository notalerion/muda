// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/startMenu/startPage/AllAppsGrid.qml & AppCategoryGrid.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../../styles/windows"

// "All" of Windows 11 25H2, in the way chosen at its right: Category (a card for each with its first apps, the
// fourth place opens the rest), Grid or List by letter
ColumnLayout {
    id: root

    required property var services
    required property var bus
    required property string screenName
    required property var entries
    required property StartPins pins
    required property Item popupParent
    property int gridColumns: 6

    readonly property var ways: [
        { id: "category", name: root.services.i18n.tr("Category") },
        { id: "grid", name: root.services.i18n.tr("Grid") },
        { id: "list", name: root.services.i18n.tr("List") }
    ]
    readonly property string way: root.services.taskbar?.get("startAll") ?? "category"

    // [{ letter, entries }], only while one of the two needs it
    readonly property var letters: {
        const groups = [];
        if (root.way === "category")
            return groups;
        for (const entry of root.entries) {
            const first = String(entry?.displayName ?? "").trim().charAt(0).normalize("NFD").charAt(0).toUpperCase();
            const letter = first.toLowerCase() !== first ? first : "#";
            if (groups[groups.length - 1]?.letter !== letter)
                groups.push({ letter: letter, entries: [] });
            groups[groups.length - 1].entries.push(entry);
        }
        return groups;
    }

    // The first line that fits wins. Names of Windows, words of the freedesktop menu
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
        const groups = root.kinds.map(kind => ({
            name: kind.name,
            entries: [],
            topEntries: [],
            miniEntries: [],
            hasMore: false
        }));
        for (const entry of root.entries) {
            const words = Array.from(entry?.categories ?? []);
            const isSettings = String(entry?.role ?? "") === "settings" || String(entry?.id ?? "") === "muda-settings";
            const at = root.kinds.findIndex(kind => isSettings ? kind.words.test("Settings") : words.some(w => kind.words.test(w)));
            groups[at < 0 ? groups.length - 1 : at].entries.push(entry);
        }
        const active = [];
        for (let i = 0; i < groups.length; i++) {
            const g = groups[i];
            if (g.entries.length === 0)
                continue;
            g.hasMore = g.entries.length > 4;
            g.topEntries = g.entries.slice(0, g.hasMore ? 3 : 4);
            g.miniEntries = g.hasMore ? g.entries.slice(3, 7) : [];
            active.push(g);
        }
        return active;
    }

    property var folder: null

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
            onClicked: wayMenu.active = true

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

            Loader {
                id: wayMenu

                active: false

                sourceComponent: WMenu {
                    id: menu

                    x: wayButton.width - implicitWidth
                    y: wayButton.height
                    downDirection: true
                    Component.onCompleted: open()
                    onClosed: wayMenu.active = false

                    Instantiator {
                        model: root.ways
                        onObjectAdded: (at, item) => menu.insertItem(at, item)
                        onObjectRemoved: (at, item) => menu.removeItem(item)

                        delegate: WMenuItem {
                            required property var modelData

                            text: modelData.name
                            checked: modelData.id === root.way
                            onTriggered: root.services.taskbar?.set("startAll", modelData.id)
                        }
                    }
                }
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
                        services: root.services
                        bus: root.bus
                        screenName: root.screenName
                        pins: root.pins
                    }
                }

                // Few apps stand in the columns of the many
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
            model: root.way === "category" ? root.categories : []

            ColumnLayout {
                id: card

                required property var modelData

                spacing: 4

                Rectangle {
                    implicitWidth: 156
                    implicitHeight: 156
                    radius: Looks.radius.large
                    color: Looks.colors.bg1
                    border.width: 1
                    border.color: Looks.colors.bgPanelSeparator

                    Grid {
                        // From the top left corner, also with fewer than four
                        x: 10
                        y: 10
                        columns: 2

                        Repeater {
                            // A category of four shows all four
                            model: card.modelData.topEntries

                            SmallButton {
                                id: appButton

                                required property var modelData
                                readonly property string appId: String(appButton.modelData?.id ?? "")
                                readonly property string appLabel: String(appButton.modelData?.displayName ?? Looks.appName(appButton.appId, String(appButton.modelData?.name ?? "")))
                                readonly property string appIcon: String(appButton.modelData?.iconSource ?? root.services.apps.iconFor(appButton.appId))

                                onClicked: {
                                    root.services.apps.launch(appButton.appId);
                                    root.bus.close("launcher", root.screenName);
                                }

                                contentItem: Item {
                                    WAppIcon {
                                        anchors.centerIn: parent
                                        iconName: appButton.appIcon
                                        implicitSize: 32
                                        tryCustomIcon: false
                                    }
                                }

                                Loader {
                                    active: appButton.shouldShowTooltip

                                    sourceComponent: WToolTip {
                                        text: appButton.appLabel
                                        extraVisibleCondition: appButton.shouldShowTooltip
                                    }
                                }
                            }
                        }

                        SmallButton {
                            visible: Boolean(card.modelData.hasMore)
                            onClicked: root.openFolder(card.modelData)

                            contentItem: Item {
                                Grid {
                                    anchors.centerIn: parent
                                    columns: 2
                                    spacing: 2

                                    Repeater {
                                        model: card.modelData.miniEntries

                                        WAppIcon {
                                            required property var modelData

                                            iconName: String(modelData?.iconSource ?? root.services.apps.iconFor(String(modelData?.id ?? "")))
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
                NumberAnimation { property: "scale"; from: 0.5; to: 1; duration: 250; easing.type: Easing.OutCubic }
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 150 }
            }
            exit: Transition {
                NumberAnimation { property: "scale"; to: 0.5; duration: Motion.menuOut; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.exit }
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
                    cellHeight: 84
                    clip: true
                    reuseItems: true
                    boundsBehavior: Flickable.DragOverBounds
                    ScrollBar.vertical: WScrollBar {}
                    model: folderPopup.visible ? (root.folder?.entries ?? []) : []

                    delegate: StartAppButton {
                        required property var modelData

                        appEntry: modelData
                        services: root.services
                        bus: root.bus
                        screenName: root.screenName
                        pins: root.pins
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
