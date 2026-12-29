// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import QtQuick

Item {
    id: root

    signal closed

    required property Item contentItem
    property real visualMargin: 12
    property int closeAnimDuration: 150
    property bool revealFromSides: false
    property bool revealFromLeft: true
    property bool barAtBottom: true

    function close() {
        closeAnim.start();
    }

    implicitHeight: root.contentItem.implicitHeight + root.visualMargin * 2
    implicitWidth: root.contentItem.implicitWidth + root.visualMargin * 2

    focus: true
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape)
            root.close();
    }

    Item {
        id: panelContent

        property real sourceEdgeMargin: -(implicitHeight + root.visualMargin)
        property real sideEdgeMargin: -(implicitWidth + root.visualMargin)

        anchors {
            left: (root.revealFromSides && !root.revealFromLeft) ? undefined : parent.left
            right: (root.revealFromSides && root.revealFromLeft) ? undefined : parent.right
            top: (!root.revealFromSides && root.barAtBottom) ? undefined : parent.top
            bottom: (!root.revealFromSides && !root.barAtBottom) ? undefined : parent.bottom
            bottomMargin: (!root.revealFromSides && root.barAtBottom) ? panelContent.sourceEdgeMargin : root.visualMargin
            topMargin: (!root.revealFromSides && !root.barAtBottom) ? panelContent.sourceEdgeMargin : root.visualMargin
            leftMargin: (root.revealFromSides && root.revealFromLeft) ? panelContent.sideEdgeMargin : root.visualMargin
            rightMargin: (root.revealFromSides && !root.revealFromLeft) ? panelContent.sideEdgeMargin : root.visualMargin
        }

        Component.onCompleted: openAnim.start()

        PropertyAnimation {
            id: openAnim

            target: panelContent
            properties: "sourceEdgeMargin,sideEdgeMargin"
            to: root.visualMargin
            duration: 200
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Looks.transition.easing.bezierCurve.easeIn
        }

        SequentialAnimation {
            id: closeAnim

            ParallelAnimation {
                PropertyAnimation {
                    target: panelContent
                    property: "sourceEdgeMargin"
                    to: -(panelContent.implicitHeight + root.visualMargin)
                    duration: root.closeAnimDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Looks.transition.easing.bezierCurve.easeOut
                }
                PropertyAnimation {
                    target: panelContent
                    property: "sideEdgeMargin"
                    to: -(panelContent.implicitWidth + root.visualMargin)
                    duration: root.closeAnimDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Looks.transition.easing.bezierCurve.easeOut
                }
            }
            ScriptAction {
                script: root.closed()
            }
        }

        implicitWidth: root.contentItem.implicitWidth
        implicitHeight: root.contentItem.implicitHeight
        children: [root.contentItem]
    }
}
