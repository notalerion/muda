// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell

Item {
    id: root

    property string text: ""
    property bool extraVisibleCondition: true
    property bool alternativeVisibleCondition: false
    property real horizontalPadding: 10
    property real verticalPadding: 5
    property real horizontalMargin: root.horizontalPadding
    property real verticalMargin: root.verticalPadding

    function updateAnchor() {
        // qmllint disable unresolved-type missing-property
        (tooltipLoader.item as PopupWindow)?.anchor.updateAnchor();
        // qmllint enable unresolved-type missing-property
    }

    readonly property bool parentHovered: (root.parent as Control)?.hovered ?? true
    readonly property bool internalVisibleCondition: (root.extraVisibleCondition && root.parentHovered) || root.alternativeVisibleCondition
    property var anchorEdges: Edges.Top
    property var anchorGravity: root.anchorEdges

    property Item contentItem: null
    property Component contentComponent: Component {
        StyledToolTipContent {
            anchors.centerIn: parent
            text: root.text
            shown: true
            horizontalPadding: root.horizontalPadding
            verticalPadding: root.verticalPadding
        }
    }

    Loader {
        id: tooltipLoader

        anchors.fill: parent
        active: root.internalVisibleCondition
        // qmllint disable uncreatable-type
        sourceComponent: PopupWindow {
            // qmllint enable uncreatable-type
            id: tipWin

            readonly property Item shownContent: root.contentItem ?? innerLoader.item

            visible: true
            anchor {
                window: root.QsWindow.window
                item: root.parent
                edges: root.anchorEdges
                gravity: root.anchorGravity
            }
            mask: Region {
                item: null
            }
            color: "transparent"
            implicitWidth: (tipWin.shownContent?.implicitWidth ?? 0) + root.horizontalMargin * 2
            implicitHeight: (tipWin.shownContent?.implicitHeight ?? 0) + root.verticalMargin * 2

            Component.onCompleted: {
                if (root.contentItem)
                    root.contentItem.parent = tipHolder;
            }
            Component.onDestruction: {
                if (root.contentItem && root.contentItem.parent === tipHolder)
                    root.contentItem.parent = root;
            }

            Item {
                id: tipHolder

                anchors.fill: parent

                Loader {
                    id: innerLoader

                    anchors.centerIn: parent
                    active: root.contentItem === null
                    sourceComponent: root.contentComponent
                }
            }
        }
    }
}
