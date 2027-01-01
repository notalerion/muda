// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces
import QtQuick.Layouts
import ".." as Style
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

    readonly property color fgColor: root.kit.fg
    readonly property color subfgColor: root.kit.subfg
    readonly property color mutedColor: root.kit.mutedFg
    readonly property color hoverColor: root.kit.navHover
    readonly property color activeColor: root.kit.navActive
    readonly property color accentColor: root.kit.accent
    readonly property color inputBg: root.kit.searchBg
    readonly property color inputBorder: root.kit.inputBorder
    readonly property color inputBottom: root.kit.inputBottomBorder
    readonly property color avatarBg: root.kit.dark ? "#ffffff" : "#fafafa"
    readonly property color avatarFg: "#868686"
    readonly property string fontFamily: root.kit.fontFamily
    readonly property int currentIdx: Number(root.nState?.currentPageIdx ?? 0)
    // The page that a row stands for may be one or two levels up, unless a search found the page itself
    readonly property int selectedIdx: root.filteredPages.some(p => p.origIndex === root.currentIdx) ? root.currentIdx : root.kit.table?.navOwner(root.currentIdx) ?? root.currentIdx
    readonly property var orderedPages: root.kit.navPages(root.pages ?? []) ?? []

    readonly property var filteredPages: root.searchQuery.trim() !== "" ? root.kit.table?.findPages(root.searchQuery) ?? [] : root.orderedPages

    function open(index: int): void {
        root.nState?.go(index);
        root.pageSelected(index);
    }

    implicitWidth: root.kit.navWidth
    implicitHeight: 520

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 9
        anchors.bottomMargin: 8
        spacing: 0

        // Windows 11 Settings account header (picture + user name + Local account)
        Rectangle {
            id: accountBlock

            Layout.fillWidth: true
            implicitHeight: 60
            radius: 4
            color: acctArea.containsMouse ? root.hoverColor : "transparent"

            RowLayout {
                anchors.fill: parent
                spacing: 12

                Rectangle {
                    implicitWidth: 60
                    implicitHeight: 60
                    radius: 30
                    color: root.avatarBg

                    RoundPicture {
                        id: avatarImg

                        anchors.fill: parent
                        source: root.userAvatar
                    }

                    // Nobody's picture
                    SettingsIcon {
                        anchors.centerIn: parent
                        visible: !avatarImg.ready
                        name: "person_filled"
                        size: 40
                        color: root.avatarFg
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: root.userName !== "" ? root.userName : String(root.strings?.localAccount ?? "")
                        color: root.fgColor
                        font.family: root.fontFamily
                        font.pixelSize: Style.Looks.text(14)
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: String(root.strings?.localAccount ?? "")
                        visible: text !== ""
                        color: root.fgColor
                        font.family: root.fontFamily
                        font.pixelSize: Style.Looks.text(12)
                        elide: Text.ElideRight
                    }
                }
            }

            TapArea {
                id: acctArea

                anchors.fill: parent
                onClicked: root.open(1006)
            }
        }

        // Windows 11 Settings "Find a setting" search box
        Rectangle {
            id: searchBox

            Layout.fillWidth: true
            Layout.topMargin: 24
            implicitHeight: 32
            radius: 4
            color: root.inputBg
            border.width: 1
            border.color: searchInput.activeFocus ? root.accentColor : root.inputBorder

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 1
                anchors.rightMargin: 1
                height: searchInput.activeFocus ? 2 : 1
                radius: 1
                color: searchInput.activeFocus ? root.accentColor : root.inputBottom
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 13
                spacing: 8

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: String(root.strings?.searchPlaceholder ?? "")
                        color: root.subfgColor
                        font.family: root.fontFamily
                        font.pixelSize: Style.Looks.text(14)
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
                        font.pixelSize: Style.Looks.text(14)
                        clip: true
                        onTextChanged: root.searchQuery = text
                        onAccepted: {
                            if (text.trim() !== "" && root.filteredPages.length > 0)
                                root.open(root.filteredPages[0].origIndex);
                        }
                        Keys.onDownPressed: navList.goTo(0)

                        HoverHandler {
                            cursorShape: Qt.IBeamCursor
                        }
                    }
                }

                SettingsIcon {
                    name: "search"
                    size: 12
                    color: root.fgColor
                }
            }
        }

        ListView {
            id: navList

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: 22
            clip: true
            spacing: 4
            boundsBehavior: Flickable.StopAtBounds
            model: root.filteredPages

            function goTo(index: int): void {
                navList.positionViewAtIndex(Math.max(0, Math.min(navList.count - 1, index)), ListView.Contain);
                navList.itemAtIndex(index)?.area.forceActiveFocus();
            }

            delegate: Item {
                id: navRow

                required property var modelData
                required property int index

                readonly property alias area: rowArea
                readonly property bool selected: navRow.modelData.origIndex === root.selectedIdx
                width: navList.width
                height: 36

                Rectangle {
                    anchors.fill: parent
                    radius: 4
                    color: navRow.selected
                        ? root.activeColor
                        : (rowArea.containsMouse ? root.hoverColor : "transparent")

                    Behavior on color {
                        ColorAnimation {
                            duration: Style.Motion.fading(90)
                        }
                    }

                    // Windows 11 left accent pill indicator
                    Rectangle {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: 3
                        height: 16
                        radius: 2
                        color: root.accentColor
                        visible: navRow.selected
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 14

                        Image {
                            Layout.preferredWidth: 20
                            Layout.preferredHeight: 20
                            asynchronous: true
                            cache: true
                            source: root.kit.navPicture(navRow.modelData.icon) ?? ""
                            sourceSize.width: Math.round(20 * Screen.devicePixelRatio)
                            sourceSize.height: Math.round(20 * Screen.devicePixelRatio)
                        }

                        Text {
                            Layout.fillWidth: true
                            text: navRow.modelData.label
                            color: root.fgColor
                            font.family: root.fontFamily
                            font.pixelSize: Style.Looks.text(14)
                            elide: Text.ElideRight
                        }
                    }
                }

                TapArea {
                    id: rowArea

                    // One stop for Tab, the arrows go through the list
                    activeFocusOnTab: activeFocus || navRow.selected || navRow.index === 0 && !root.filteredPages.some(p => p.origIndex === root.selectedIdx)
                    onActiveFocusChanged: {
                        if (activeFocus)
                            navList.positionViewAtIndex(navRow.index, ListView.Contain);
                    }
                    Keys.onUpPressed: navRow.index === 0 ? searchInput.forceActiveFocus() : navList.goTo(navRow.index - 1)
                    Keys.onDownPressed: navList.goTo(navRow.index + 1)

                    anchors.fill: parent
                    onClicked: root.open(navRow.modelData.origIndex)
                }
            }
        }
    }
}
