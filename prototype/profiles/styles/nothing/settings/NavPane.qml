// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import "pages"

Item {
    id: root

    property var nState: null
    property var pages: []
    property var kit: null
    property var tokens: ({})
    property var strings: ({})
    property string userName: ""
    property string userAvatar: ""

    signal pageSelected(index: int)

    property string searchQuery: ""

    readonly property color fgColor: root.kit?.fg ?? "#f2f2f2"
    readonly property color subfgColor: root.kit?.subfg ?? "#8c8c8c"
    readonly property color mutedColor: root.kit?.mutedFg ?? "#5c5c5c"
    readonly property color hoverColor: root.kit?.navHover ?? "#141414"
    readonly property color activeColor: root.kit?.navActive ?? "#1a1a1a"
    readonly property color cardBorder: root.kit?.cardBorderColor ?? "#262626"
    readonly property color inputBg: root.kit?.inputBg ?? "#0a0a0a"
    readonly property color inputBorder: root.kit?.inputBorder ?? "#2a2a2a"
    readonly property color inputFocus: root.kit?.inputFocusBorder ?? "#f2f2f2"
    readonly property color accentColor: root.kit?.accent ?? "#d71921"
    readonly property string dotFont: root.kit?.dotFont ?? "Doto"
    readonly property string fontFamily: root.kit?.fontFamily ?? "Space Grotesk"
    readonly property string monoFont: root.kit?.monoFont ?? "Space Mono"
    readonly property int currentIdx: root.nState ? Number(root.nState.currentPageIdx ?? 0) : 0
    readonly property string userInitial: {
        const s = root.userName.trim();
        return s.length > 0 ? s.slice(0, 1).toUpperCase() : "";
    }

    readonly property var normalizedPages: {
        const list = root.pages ?? [];
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const p = list[i];
            if (!p)
                continue;
            out.push({
                origIndex: i,
                label: String(p.label ?? ""),
                icon: String(p.icon ?? ""),
                category: String(p.category ?? ""),
                description: `${p.description ?? ""} ${p.words ?? ""}`
            });
        }
        const own = root.kit?.table?.navPages() ?? [];
        const kinds = ["appearance", "connectivity", "system", "shell", "about"];
        return [...out.map(p => own.find(o => o.replaces && o.replaces === p.icon) ?? p), ...own.filter(o => !out.some(p => p.icon === o.replaces))].map((page, at) => ({ page, at })).sort((a, b) => kinds.indexOf(a.page.category) - kinds.indexOf(b.page.category) || a.at - b.at).map(p => p.page);
    }

    readonly property var filteredPages: {
        const words = root.searchQuery.toLowerCase().split(/\s+/).filter(Boolean);
        return root.normalizedPages.filter(p => {
            const text = `${p.label} ${p.description}`.toLowerCase();
            return words.every(w => text.includes(w));
        });
    }

    implicitWidth: root.kit?.navWidth ?? 268
    implicitHeight: 520

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        spacing: 12

        // Halftone dot-matrix account header
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 56
            radius: 14
            color: root.activeColor
            border.width: 1
            border.color: root.cardBorder

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 12
                spacing: 10

                // Circular 5x5 halftone dot-matrix badge with Doto initial
                Rectangle {
                    implicitWidth: 38
                    implicitHeight: 38
                    radius: 19
                    color: root.inputBg
                    border.width: 1
                    border.color: root.cardBorder
                    clip: true

                    Grid {
                        anchors.centerIn: parent
                        columns: 5
                        spacing: 3
                        visible: root.userInitial === ""

                        Repeater {
                            model: 25

                            Rectangle {
                                required property int index
                                readonly property int gx: (index % 5) - 2
                                readonly property int gy: Math.floor(index / 5) - 2
                                readonly property int d2: gx * gx + gy * gy

                                width: 3
                                height: 3
                                radius: 1.5
                                visible: d2 <= 5
                                color: d2 === 0 ? root.accentColor : root.subfgColor
                                opacity: d2 === 0 ? 1.0 : 0.45
                            }
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: root.userInitial !== ""
                        text: root.userInitial
                        textFormat: Text.PlainText
                        color: root.fgColor
                        font {
                            family: root.dotFont
                            pixelSize: 18
                            weight: Font.Black
                            variableAxes: ({ "ROND": 100, "wght": 900 })
                        }

                    // The user's own picture lies over the letter
                    Image {
                        id: photo

                        anchors.fill: parent
                        anchors.margins: 2
                        source: root.userAvatar
                        sourceSize: Qt.size(80, 80)
                        fillMode: Image.PreserveAspectCrop
                        visible: false
                    }
                    Rectangle {
                        id: circle

                        anchors.fill: photo
                        radius: width / 2
                        color: root.inputBg
                        layer.enabled: true
                        visible: photo.status === Image.Ready
                    }
                    MultiEffect {
                        anchors.fill: photo
                        visible: photo.status === Image.Ready
                        source: photo
                        maskEnabled: true
                        maskSource: circle
                    }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: root.userName !== "" ? root.userName : String(root.strings?.localAccount ?? "")
                        textFormat: Text.PlainText
                        color: root.fgColor
                        font.family: root.fontFamily
                        font.pixelSize: 14
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: String(root.strings?.localAccount ?? "")
                        visible: text !== ""
                        textFormat: Text.PlainText
                        color: root.subfgColor
                        font {
                            family: root.monoFont
                            pixelSize: 10
                            letterSpacing: 1.1
                            capitalization: Font.AllUppercase
                        }
                        elide: Text.ElideRight
                    }
                }
            }
        }

        // Rounded monochrome pill search input
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 36
            radius: 18
            color: root.inputBg
            border.width: 1
            border.color: searchInput.activeFocus ? root.inputFocus : root.inputBorder

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 8

                SettingsIcon {
                    name: "search"
                    size: 14
                    color: root.subfgColor
                    accentColor: root.accentColor
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: String(root.strings?.searchPlaceholder ?? "")
                        textFormat: Text.PlainText
                        color: root.mutedColor
                        font.family: root.fontFamily
                        font.pixelSize: 13
                        visible: searchInput.text === "" && text !== ""
                        elide: Text.ElideRight
                    }

                    TextInput {
                        id: searchInput

                        activeFocusOnTab: true
                        anchors.fill: parent
                        verticalAlignment: TextInput.AlignVCenter
                        color: root.fgColor
                        selectionColor: root.accentColor
                        font.family: root.fontFamily
                        font.pixelSize: 13
                        clip: true
                        onTextChanged: root.searchQuery = text
                    }
                }
            }
        }

        ListView {
            id: navList

            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 4
            model: root.filteredPages
            // Keeps the chosen page in sight
            currentIndex: root.filteredPages.findIndex(p => p.origIndex === root.currentIdx)

            delegate: Item {
                id: navRow

                required property var modelData
                required property int index
                readonly property alias area: rowArea

                function beside(by: int): void {
                    navList.positionViewAtIndex(Math.max(0, Math.min(navList.count - 1, navRow.index + by)), ListView.Contain);
                    navList.itemAtIndex(navRow.index + by)?.area.forceActiveFocus();
                }

                // A gap before each kind
                readonly property int gap: navRow.index > 0 && root.filteredPages[navRow.index - 1]?.category !== navRow.modelData.category ? 12 : 0
                readonly property bool selected: navRow.modelData.origIndex === root.currentIdx
                readonly property string iconKey: {
                    if (root.kit && typeof root.kit.icon === "function")
                        return String(root.kit.icon(navRow.modelData.icon));
                    return String(navRow.modelData.icon ?? "");
                }

                width: navList.width
                height: 38 + navRow.gap

                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: navRow.gap
                    radius: 12
                    color: navRow.selected
                        ? root.activeColor
                        : (rowArea.containsMouse ? root.hoverColor : "transparent")
                    border.width: navRow.selected ? 1 : 0
                    border.color: navRow.selected ? root.cardBorder : "transparent"

                    Behavior on color {
                        ColorAnimation {
                            duration: 90
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10

                        Item {
                            implicitWidth: 16
                            implicitHeight: 16

                            SettingsIcon {
                                anchors.centerIn: parent
                                name: navRow.iconKey
                                size: 15
                                color: navRow.selected ? root.fgColor : root.subfgColor
                                accentColor: root.accentColor
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: navRow.modelData.label
                            textFormat: Text.PlainText
                            color: navRow.selected ? root.fgColor : root.subfgColor
                            font.family: root.fontFamily
                            font.pixelSize: 13
                            font.weight: navRow.selected ? Font.Medium : Font.Normal
                            elide: Text.ElideRight
                        }

                        // Single signature red LED dot for active focus
                        Rectangle {
                            visible: navRow.selected
                            implicitWidth: 6
                            implicitHeight: 6
                            radius: 3
                            color: root.accentColor
                            Layout.alignment: Qt.AlignVCenter
                        }
                    }
                }

                Tap {
                    id: rowArea

                    // One stop for Tab, the arrows go through the list
                    activeFocusOnTab: activeFocus || navRow.selected || navRow.index === 0 && !root.filteredPages.some(p => p.origIndex === root.currentIdx)
                    ringRadius: 12
                    onActiveFocusChanged: {
                        if (activeFocus)
                            navList.positionViewAtIndex(navRow.index, ListView.Contain);
                    }
                    Keys.onUpPressed: navRow.beside(-1)
                    Keys.onDownPressed: navRow.beside(1)

                    anchors.fill: parent
                    anchors.topMargin: navRow.gap
                    cursorShape: Qt.PointingHandCursor
                    onClicked: event => {
                        if (root.nState) {
                            root.nState.currentPageIdx = navRow.modelData.origIndex;
                            if (typeof root.nState.closeSubPage === "function")
                                root.nState.closeSubPage();
                        }
                        root.pageSelected(navRow.modelData.origIndex);
                        // The list gives the keyboard to its new current row as a whole
                        if (!event)
                            rowArea.forceActiveFocus();
                    }
                }
            }
        }
    }
}
