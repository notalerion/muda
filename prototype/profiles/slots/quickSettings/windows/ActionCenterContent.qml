// Adapted from end-4/dots-hyprland (waffle/actionCenter/ActionCenterContent.qml
// and waffle/actionCenter/mainPage/MainPageBody.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.pieces
import "../../../styles/windows"

PanelView {
    id: root

    required property var services
    required property var bus
    property string screenName: ""
    property var toggles: null
    property bool barAtBottom: true
    property real visualMargin: 12
    readonly property real openProgress: way.progress

    readonly property bool hasActiveMedia: Boolean(root.services?.media?.there)

    function resetState(): void {
        stackView.home();
        mainToggles.currentPage = 0;
    }

    motion: way
    onOpening: root.resetState()

    implicitWidth: bodyCol.implicitWidth + root.visualMargin * 2
    implicitHeight: bodyCol.implicitHeight + root.visualMargin * 2

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape && stackView.depth > 1) {
            root.popSubPage();
            event.accepted = true;
        }
    }

    PanelMotion {
        id: way

        solid: true
        onClosed: root.resetState()
    }

    function pushSubPage(page: string, properties: var): void {
        stackView.push(Qt.resolvedUrl(page), properties);
    }

    function leave(): void {
        root.bus.close("quickSettings", root.screenName);
    }

    function openSettings(page: string): void {
        root.leave();
        root.services.session.openSettings(page);
    }

    function popSubPage(): void {
        if (stackView.depth > 1)
            stackView.pop();
    }

    Connections {
        target: stackView.currentItem as ControlPage

        function onBackRequested(): void {
            root.popSubPage();
        }

        function onSettingsRequested(page: string): void {
            root.openSettings(page);
        }
    }

    Item {
        id: panelContent

        anchors {
            left: parent.left
            right: parent.right
            top: root.barAtBottom ? undefined : parent.top
            bottom: root.barAtBottom ? parent.bottom : undefined
            margins: root.visualMargin
        }
        implicitWidth: bodyCol.implicitWidth
        implicitHeight: bodyCol.implicitHeight
        opacity: way.fade
        transform: Translate {
            y: (1 - root.openProgress) * (root.barAtBottom ? (panelContent.implicitHeight + root.visualMargin) : -(panelContent.implicitHeight + root.visualMargin))
        }

        ColumnLayout {
            id: bodyCol

            anchors {
                left: parent.left
                right: parent.right
                top: root.barAtBottom ? undefined : parent.top
                bottom: root.barAtBottom ? parent.bottom : undefined
            }
            spacing: 12

            Loader {
                Layout.fillWidth: true
                active: root.hasActiveMedia
                visible: active && stackView.depth === 1

                sourceComponent: WPane {
                    contentItem: MediaPaneContent {}
                }
            }

            WPane {
                Layout.fillWidth: true

                contentItem: WStackView {
                    id: stackView

                    // A list comes in from the right, and leaves that way
                    moveDistance: -72
                    fadeDuration: 130

                    implicitWidth: initItem.implicitWidth
                    implicitHeight: initItem.implicitHeight

                    initialItem: WPanelPageColumn {
                        id: initItem

                        BodyRectangle {
                            implicitHeight: bodyLayout.implicitHeight

                            ColumnLayout {
                                id: bodyLayout

                                anchors.fill: parent
                                spacing: 0

                                MainPageBodyToggles {
                                    id: mainToggles

                                    Layout.fillWidth: true
                                    toggles: root.toggles?.length > 0 ? root.toggles : mainToggles.defaultToggles
                                    onOpenMenuRequested: (page, properties) => root.pushSubPage(page, properties)
                                    onSettingsRequested: page => root.openSettings(page)
                                    onLeaving: root.leave()
                                }

                                Rectangle {
                                    implicitHeight: 1
                                    Layout.fillWidth: true
                                    color: Looks.colors.bgPanelSeparator
                                }

                                MainPageBodySliders {
                                    Layout.fillWidth: true
                                    Layout.margins: 12
                                    Layout.topMargin: 18
                                    Layout.bottomMargin: 15
                                    screenName: root.screenName
                                    onOpenVolumeControl: root.pushSubPage("VolumeControl.qml", {})
                                }
                            }
                        }

                        WPanelSeparator {}

                        MainPageFooter {
                            Layout.fillWidth: true
                            onSettingsRequested: page => root.openSettings(page)
                        }
                    }

                    WayBack {
                        can: stackView.depth > 1
                        form: stackView.currentItem
                        onBack: root.popSubPage()
                    }
                }
            }
        }
    }
}
