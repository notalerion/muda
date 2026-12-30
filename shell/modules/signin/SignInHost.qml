// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia
import Caelestia.Scheme
import qs.components.filedialog
import qs.modules.nexus
import qs.services

// The windows of services/NetworkSignIn.qml. A style draws the inside with NetworkSignIn.qml beside its
// settings pages; without one, or when that one is broken, it is ours.
Scope {
    id: root

    LazyLoader {
        active: NetworkSignIn.open

        FloatingWindow {
            id: win

            readonly property int wanted: Math.max(200, Math.round(content.item?.implicitHeight ?? 0))

            title: NetworkSignIn.name
            color: SettingsKit.active ? SettingsKit.colorValue("windowBg", SettingsKit.colorValue("bg", Colours.tPalette.surface)) : Colours.tPalette.surface
            implicitWidth: 480
            implicitHeight: win.wanted
            // One size only: such a window floats
            minimumSize: Qt.size(480, win.wanted)
            maximumSize: Qt.size(480, win.wanted)

            onVisibleChanged: {
                if (!visible)
                    NetworkSignIn.close();
            }
            Component.onDestruction: Qt.callLater(() => CUtils.trimHeap())

            Loader {
                id: content

                property bool own: false

                width: parent.width
                focus: true

                function load(): void {
                    if (SettingsKit.active && !content.own)
                        content.setSource(`${SettingsKit.kitDir}/pages/NetworkSignIn.qml`, {
                            kit: SettingsKit.kit,
                            services: SettingsKit.services,
                            sign: NetworkSignIn
                        });
                    else
                        content.setSource("SignInContent.qml");
                }

                Component.onCompleted: content.load()
                onStatusChanged: {
                    if (content.status === Loader.Error && !content.own) {
                        content.own = true;
                        Qt.callLater(content.load);
                    }
                }
            }
        }
    }

    FileDialog {
        id: picker

        title: NetworkSignIn.picking?.title ?? ""
        nameFilters: NetworkSignIn.picking?.filters ?? []
        onAccepted: path => {
            const done = NetworkSignIn.picking?.done;
            NetworkSignIn.picking = null;
            done?.(path);
        }
        onRejected: NetworkSignIn.picking = null
    }

    Connections {
        target: NetworkSignIn

        function onPickingChanged(): void {
            if (NetworkSignIn.picking)
                picker.open();
        }
    }
}
