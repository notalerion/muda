// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus
import qs.modules.nexus.common

// The chosen picture in its round frame, to move and zoom
PageBase {
    id: root

    readonly property var accounts: SettingsKit.services?.accounts ?? null

    title: Tr.tr("Adjust your picture")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.large

        Loader {
            id: crop

            Layout.alignment: Qt.AlignHCenter
            source: root.accounts?.cropper ?? ""
            onLoaded: {
                item.source = root.nState.newPicture;
                item.shade = Qt.binding(() => Qt.alpha(SettingsKit.colorValue("bg", Colours.palette.surface), 0.7));
            }
        }

        NoteText {
            horizontalAlignment: Text.AlignHCenter
            bad: Boolean(crop.item?.failed)
            text: bad ? Tr.tr("This picture cannot be read") : Tr.tr("Drag the picture to move it")
        }

        SliderRow {
            first: true
            last: true
            icon: "zoom_in"
            label: Tr.tr("Zoom")
            valueLabel: `${(crop.item?.zoom ?? 1).toFixed(1)}×`
            value: ((crop.item?.zoom ?? 1) - 1) / ((crop.item?.maxZoom ?? 5) - 1)
            onMoved: v => {
                if (crop.item)
                    crop.item.zoom = 1 + v * (crop.item.maxZoom - 1);
            }
        }

        FormButtons {
            nState: root.nState
            accept: Tr.tr("Use it")
            ready: Boolean(crop.item?.ready) && !root.accounts?.busy
            onAccepted: crop.item.save(file => {
                if (file !== "")
                    root.accounts.setPicture(file);
                root.nState.closeSubPage();
            })
        }
    }
}
