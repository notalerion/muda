pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.nexus

// A page that only the active style has, such as Home of the windows style.
// The look comes from the style; title, scrolling and data are the same as for every page.
PageBase {
    id: root

    property bool failed: false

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

        function onKitChanged(): void {
            if (loader.item && loader.source.toString() === String(SettingsKit.pageUrl(nState.currentPageIdx)))
                loader.item.kit = SettingsKit.kit;
            else
                root.load();
        }
    }

    Item {
        anchors.horizontalCenter: parent?.horizontalCenter
        width: root.cappedWidth
        implicitHeight: root.failed ? note.implicitHeight : loader.implicitHeight

        FailedNote {
            id: note

            width: parent.width
            visible: root.failed
            page: root.nState.currentPageIdx
        }

        Loader {
            id: loader

            width: parent.width
            asynchronous: true

            onStatusChanged: {
                root.failed = status === Loader.Error;
            }
            onLoaded: {
                item.services = Qt.binding(() => SettingsKit.services);
                item.kit = SettingsKit.kit;
                if (item.flickable !== undefined)
                    item.flickable = root.flickable;
                if (root.nState.intoPage)
                    item.nextItemInFocusChain(true)?.forceActiveFocus(Qt.TabFocusReason);
            }
        }
    }
}
