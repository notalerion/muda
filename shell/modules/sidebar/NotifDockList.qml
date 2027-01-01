pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Components
import Caelestia.Config
import Caelestia.Models
import qs.components
import qs.components.widgets.notifs
import qs.services

LazyListView {
    id: root

    required property Props props
    required property Flickable container
    required property ScreenState screenState

    anchors.left: parent?.left
    anchors.right: parent?.right
    implicitHeight: contentHeight

    spacing: Tokens.spacing.small
    readyDelay: 1
    cacheBuffer: 400
    asynchronous: true

    onViewportAdjustNeeded: d => {
        if (contentYAnim.running)
            contentYAnim.complete();
        contentYAnim.to = Math.max(0, container.contentY + d);
        contentYAnim.start();
    }

    useCustomViewport: true
    viewport: Qt.rect(0, container.contentY, width, container.height)

    removeDuration: Tokens.anim.durations.normal

    model: ScriptModel {
        values: [...Notifs.groups]
    }

    delegate: Component {
        NotifSwipeArea {
            id: notif

            required property int index
            required property NotifGroup modelData

            readonly property bool closed: card.notifs.length === 0

            function toggleExpand(expand: bool): void {
                if (expand) {
                    if (!expanded)
                        root.props.expandedNotifs.push(modelData.appName);
                } else if (expanded) {
                    root.props.expandedNotifs.splice(root.props.expandedNotifs.indexOf(modelData.appName), 1);
                }
            }

            function closeAll(): void {
                clearTimer.leaving = [...modelData.notifs];
                clearTimer.start();
            }

            Component.onDestruction: {
                if (closed && expanded)
                    toggleExpand(false);
            }

            LazyListView.trackViewport: !expanded && card.nonAnimHeight < card.implicitHeight
            LazyListView.preferredHeight: closed ? 0 : card.nonAnimHeight
            LazyListView.visibleHeight: card.implicitHeight
            implicitHeight: card.implicitHeight

            opacity: LazyListView.removing || closed || LazyListView.adding ? 0 : 1
            scale: LazyListView.adding ? 0 : 1

            expanded: root.props.expandedNotifs.includes(modelData.appName)
            enabled: !closed

            onClosedChanged: {
                if (closed)
                    slideOut.start();
            }
            onRequestExpand: expand => toggleExpand(expand)
            onSwiped: closeAll()
            onDismissed: closeAll()
            onTapped: card.press()

            Anim {
                id: slideOut

                target: notif
                property: "x"
                to: notif.x >= 0 ? notif.width : -notif.width
            }

            Timer {
                id: clearTimer

                property var leaving: []

                interval: 15
                repeat: true
                triggeredOnStart: true
                onTriggered: {
                    const notifs = notif.modelData.notifs.filter(n => leaving.includes(n));
                    if (notifs.length === 0) {
                        leaving = [];
                        stop();
                        if (!notif.closed)
                            notif.x = 0;
                        return;
                    }

                    for (const n of notifs.slice(0, 30))
                        n.dismiss();
                }
            }

            NotifGroupCard {
                id: card

                group: notif.modelData
                container: root.container
                expanded: notif.expanded
                baseLayer: 1
                onRequestExpand: expand => notif.toggleExpand(expand)
                onSwiped: notif => notif.dismiss()
                onOpened: root.screenState.sidebar = false
            }

            Behavior on y {
                enabled: notif.LazyListView.ready

                Anim {}
            }

            Behavior on opacity {
                Anim {
                    type: Anim.DefaultEffects
                }
            }

            Behavior on scale {
                Anim {}
            }
        }
    }

    Anim {
        id: contentYAnim

        target: root.container
        property: "contentY"
    }
}
