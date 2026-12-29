// Adapted from end-4/dots-hyprland (waffle/actionCenter/ActionCenterContent.qml
// and waffle/actionCenter/mainPage/MainPageBody.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../../styles/windows"

Item {
    id: root

    signal closed

    required property var services
    required property var bus
    property string screenName: ""
    property var customToggles: null
    property bool barAtBottom: true
    property real visualMargin: 12
    property bool startOpen: false
    property real openProgress: 0

    readonly property bool hasActiveMedia: Boolean(root.services?.media?.playing) || String(root.services?.media?.title ?? "") !== ""

    function resetState(): void {
        while (stackView.depth > 1)
            stackView.pop(null, StackView.Immediate);
    }

    function open(): void {
        closeAnim.stop();
        root.resetState();
        root.openProgress = 0;
        openAnim.start();
        root.forceActiveFocus();
    }

    function close(): void {
        openAnim.stop();
        if (!closeAnim.running)
            closeAnim.start();
    }

    Component.onCompleted: {
        if (root.startOpen)
            root.open();
    }

    implicitWidth: bodyCol.implicitWidth + root.visualMargin * 2
    implicitHeight: bodyCol.implicitHeight + root.visualMargin * 2

    focus: true
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            if (stackView.depth > 1)
                root.popSubPage();
            else
                root.close();
            event.accepted = true;
        }
    }

    PropertyAnimation {
        id: openAnim

        target: root
        property: "openProgress"
        to: 1
        duration: 250
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0, 0, 0, 1, 1, 1]
    }

    SequentialAnimation {
        id: closeAnim

        PropertyAnimation {
            target: root
            property: "openProgress"
            to: 0
            duration: 167
            easing.type: Easing.BezierSpline
            easing.bezierCurve: [1, 0, 1, 1, 1, 1]
        }
        ScriptAction {
            script: {
                root.resetState();
                root.closed();
            }
        }
    }

    function pushSubPage(pageComp: Component): void {
        if (!pageComp)
            return;
        const item = stackView.push(pageComp);
        if (item && item.backRequested)
            item.backRequested.connect(root.popSubPage);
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
        opacity: root.openProgress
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

            WPane {
                visible: root.hasActiveMedia && stackView.depth === 1
                Layout.fillWidth: true

                contentItem: MediaPaneContent {
                    services: root.services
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
                                    Layout.fillWidth: true
                                    services: root.services
                                    bus: root.bus
                                    screenName: root.screenName
                                    toggles: root.customToggles && root.customToggles.length > 0 ? root.customToggles : defaultToggles
                                    onOpenMenuRequested: pageComp => root.pushSubPage(pageComp)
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
                                    onOpenVolumeControl: root.pushSubPage(outputVolumePageComp)
                                }
                            }
                        }

                        WPanelSeparator {}

                        MainPageFooter {
                            Layout.fillWidth: true
                            services: root.services
                            bus: root.bus
                            screenName: root.screenName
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

    Component {
        id: outputVolumePageComp

        VolumeControl {
            services: root.services
            bus: root.bus
            screenName: root.screenName
            output: true
        }
    }
}
