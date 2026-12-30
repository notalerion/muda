pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.nexus

// A page that only the active style has, such as Home of the windows style.
// The look comes from the style; title, scrolling and data are the same as for every page.
PageBase {
    id: root

    title: ""
    Component.onCompleted: load()

    // The page has its data from the start, so its own onCompleted can use it
    function load(): void {
        const url = SettingsKit.pageUrl(nState.currentPageIdx);
        if (url === "") {
            nState.currentPageIdx = 0;
            return;
        }
        loader.setSource(url, {
            nState,
            sys: SettingsData,
            services: SettingsKit.services,
            kit: SettingsKit.kit
        });
    }

    // Another style can have its own page under the same number, or none
    readonly property Connections styleWatch: Connections {
        target: SettingsKit

        function onKitDirChanged(): void {
            root.load();
        }
    }

    Loader {
        id: loader

        anchors.horizontalCenter: parent?.horizontalCenter
        width: root.cappedWidth
        asynchronous: true

        onStatusChanged: {
            if (status === Loader.Error) {
                root.nState.plainPages = true;
                root.nState.currentPageIdx = 0;
            }
        }
        onLoaded: {
            item.services = Qt.binding(() => SettingsKit.services);
            item.kit = Qt.binding(() => SettingsKit.kit);
            if (root.nState.intoPage)
                item.nextItemInFocusChain(true)?.forceActiveFocus(Qt.TabFocusReason);
        }
    }
}
