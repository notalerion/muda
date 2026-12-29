// SPDX-License-Identifier: GPL-3.0-or-later
// The cards of modules/widgets as a page of the dashboard
import QtQuick
import qs.components
import qs.modules.nexus

Item {
    id: root

    required property ScreenState screenState

    // Room for the round corners of the page
    implicitWidth: loader.implicitWidth + 16
    implicitHeight: loader.implicitHeight + 16

    Loader {
        id: loader

        x: 8
        y: 8
        Component.onCompleted: setSource(SettingsKit.services.widgets.board, {
            engine: SettingsKit.services.widgets.engine
        })
        onLoaded: {
            item.live = Qt.binding(() => root.screenState.dashboard);
            item.screen = root.screenState.modelData.name;
            item.most = Qt.binding(() => Math.max(1, Math.min(3, Math.floor(root.screenState.modelData.width / 420))));
            item.room = Qt.binding(() => root.screenState.modelData.height * 0.7);
            root.screenState.dashboardTyping = true;
        }
    }

    Component.onDestruction: root.screenState.dashboardTyping = false
}
