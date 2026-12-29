// Adapted from end-4/dots-hyprland (waffle/onScreenDisplay/OSDValue.qml), GPL-3.0-only.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../styles/windows"

// Fades in while it rises a little, and fades out where it is
Item {
    id: root

    property bool barAtBottom: true
    property bool shown: false

    signal closed()

    required property string iconName
    property real value: 0
    property bool showNumber: true
    property int timeoutMs: 2000
    property bool autoClose: true
    property bool closing: false

    readonly property alias timer: autoCloseTimer

    function requestClose(): void {
        if (root.closing)
            return;
        root.closing = true;
        root.shown = false;
        fadeOut.start();
    }

    implicitWidth: pane.implicitWidth + 24
    implicitHeight: pane.implicitHeight + 24
    Component.onCompleted: root.shown = true

    Timer {
        id: fadeOut

        interval: Motion.panelOut + 13
        onTriggered: root.closed()
    }

    Timer {
        id: autoCloseTimer

        running: root.autoClose
        interval: root.timeoutMs
        repeat: false
        onTriggered: {
            if (root.autoClose)
                root.requestClose();
        }
    }

    WPane {
        id: pane

        property real offsetY: root.shown || root.closing ? 0 : (root.barAtBottom ? 12 : -12)

        anchors.centerIn: parent
        opacity: root.shown ? 1 : 0
        transform: Translate {
            y: pane.offsetY
        }

        Behavior on opacity {
            NumberAnimation {
                duration: Motion.panelOut
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Motion.exit
            }
        }
        Behavior on offsetY {
            NumberAnimation {
                duration: Motion.menuIn
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Motion.enter
            }
        }

        borderColor: Looks.colors.ambientShadow

        contentItem: Item {
            implicitWidth: root.showNumber ? 190 : 168
            implicitHeight: 44

            RowLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 12

                FluentIcon {
                    Layout.alignment: Qt.AlignVCenter
                    genuine: true
                    icon: root.iconName
                    implicitSize: 16
                }

                WProgressBar {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    Layout.rightMargin: root.showNumber ? 0 : 3
                    value: root.value
                }

                WTextWithFixedWidth {
                    visible: root.showNumber
                    longestText: "100"
                    text: String(Math.round(root.value * 100))
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }
    }
}
