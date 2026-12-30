// SPDX-License-Identifier: GPL-3.0-or-later
// Adapted from end-4/dots-hyprland (modules/waffle/startMenu/StartMenuContent.qml), GPL-3.0.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

WPane {
    id: root

    required property var services
    required property var bus
    required property string screenName
    property bool panelActive: true

    property string searchQuery: ""
    readonly property bool searching: root.searchQuery.trim().length > 0

    readonly property StartPins pins: StartPins {
        services: root.services
    }

    function focusSearch(): void {
        searchBar.forceFocus();
    }

    function reset(): void {
        root.searchQuery = "";
        searchBar.text = "";
    }

    function resetForOpen(): void {
        root.reset();
        startPage.reset();
        (searchLoader.item as SearchPageContent)?.reset();
    }

    function resetForClose(): void {
        root.reset();
        startPage.resetForClose();
    }

    function handleEscape(): void {
        if (root.searching) {
            root.reset();
            searchBar.forceFocus();
        } else {
            root.bus.close("launcher", root.screenName);
        }
    }

    radius: root.panelActive ? Looks.radius.large : 0

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            root.handleEscape();
            event.accepted = true;
            return;
        }
        if (root.searching) {
            if (event.key === Qt.Key_Down) {
                (searchLoader.item as SearchPageContent)?.moveSelection(1);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Up) {
                (searchLoader.item as SearchPageContent)?.moveSelection(-1);
                event.accepted = true;
                return;
            }
        }
        if (!searchBar.searchInput.activeFocus && event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 0x20) {
            searchBar.forceFocus();
            searchBar.text += event.text;
            event.accepted = true;
        }
    }

    contentItem: Item {
        implicitWidth: Math.max(258, root.width - 2)
        implicitHeight: Math.max(258, root.height - 2)
        width: implicitWidth
        height: implicitHeight

        WPanelPageColumn {
            anchors.fill: parent

            SearchBar {
                id: searchBar

                Layout.fillWidth: true
                services: root.services
                onTextChanged: root.searchQuery = searchBar.text
                onAccepted: {
                    if (root.searching)
                        (searchLoader.item as SearchPageContent)?.launchCurrent();
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                StartPageContent {
                    id: startPage

                    anchors.fill: parent
                    visible: !root.searching
                    services: root.services
                    bus: root.bus
                    screenName: root.screenName
                    pins: root.pins
                }

                Loader {
                    id: searchLoader

                    anchors.fill: parent
                    active: root.searching
                    visible: root.searching

                    sourceComponent: SearchPageContent {
                        services: root.services
                        bus: root.bus
                        screenName: root.screenName
                        pins: root.pins
                        searchQuery: root.searching ? root.searchQuery : ""
                        onClearSearch: {
                            root.reset();
                            searchBar.forceFocus();
                        }
                    }
                }
            }
        }
    }
}
