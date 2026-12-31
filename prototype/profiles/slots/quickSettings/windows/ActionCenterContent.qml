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
    property var customToggles: null
    property bool barAtBottom: true
    property real visualMargin: 12
    readonly property real openProgress: way.progress

    readonly property bool hasActiveMedia: Boolean(root.services?.media?.playing) || String(root.services?.media?.title ?? "") !== ""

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

    function pushSubPage(pageComp: Component): void {
        const item = stackView.push(pageComp) as ControlPage;
        item?.backRequested.connect(root.popSubPage);
        item?.settingsRequested.connect(root.openSettings);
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
                    contentItem: MediaPaneContent {
                        services: root.services
                    }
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
                                    services: root.services
                                    toggles: root.customToggles && root.customToggles.length > 0 ? root.customToggles : mainToggles.defaultToggles
                                    onOpenMenuRequested: pageComp => root.pushSubPage(pageComp)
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
                                    services: root.services
                                    screenName: root.screenName
                                    onOpenVolumeControl: root.pushSubPage(mainToggles.outputPage)
                                }
                            }
                        }

                        WPanelSeparator {}

                        MainPageFooter {
                            Layout.fillWidth: true
                            services: root.services
                            onSettingsRequested: page => root.openSettings(page)
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.BackButton
                        onClicked: root.popSubPage()
                    }
                }
            }
        }
    }
}
