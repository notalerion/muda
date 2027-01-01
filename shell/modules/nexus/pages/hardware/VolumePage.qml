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

PageBase {
    id: root

    readonly property var service: SettingsKit.services?.disks ?? null
    readonly property var part: [].concat(...(root.service?.disks ?? []).map(d => d.parts)).find(p => p.key !== "" && p.key === root.nState.selectedVolume) ?? null
    readonly property bool open: (root.part?.mounts.length ?? 0) > 0
    readonly property bool can: root.part !== null && !root.service.busy

    onPartChanged: {
        // Auto close when the drive was taken out
        if (!root.part)
            root.nState.closeSubPage();
    }

    title: root.part?.label || root.part?.device || ""
    isSubPage: true
    Component.onCompleted: {
        if (root.service)
            root.service.error = "";
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        ToggleRow {
            first: true
            disabled: !root.can || root.part.system || !root.part.ends
            icon.name: "volume_up"
            text: Tr.tr("In use")
            subtext: root.part?.system ? Tr.tr("The running system is on it") : root.part?.locked ? Tr.tr("It is locked. Open it in the file manager with its password") : root.open ? root.part.mounts[0] : root.part?.ends ? Tr.tr("Its files are not reachable now") : Tr.tr("It holds no files")
            checked: root.open
            onToggled: checked ? root.service.mount(root.part.key) : root.service.unmount(root.part.key)
        }

        RowButton {
            visible: root.open
            icon: "folder_open"
            text: Tr.tr("Open")
            onClicked: SettingsKit.services.devices.openPath(root.part.mounts[0])
        }

        ToggleRow {
            // Lines of fstab that somebody else wrote stay as they are
            disabled: !root.can || root.part.system || !root.part.ends || (root.part.start && !root.part.startOurs)
            icon.name: "startup"
            text: Tr.tr("Open it at every start")
            subtext: root.part?.start && !root.part.startOurs ? Tr.tr("The system takes care of it") : Tr.tr("In a folder below /mnt")
            checked: root.part?.start ?? false
            onToggled: root.service.start(root.part.key, checked)
        }

        TextFieldRow {
            last: true
            enabled: root.can && root.part.names
            label: Tr.tr("Name")
            subtext: root.part?.names ? Tr.tr("%1 characters at most").arg(root.part.longest) : Tr.tr("This one cannot be renamed here")
            maximumLength: Math.max(1, root.part?.longest ?? 1, value.length)
            value: root.part?.label ?? ""
            onEditingFinished: value => {
                if (root.part?.names && value !== root.part.label)
                    root.service.label(root.part.key, value);
            }
        }

        NoteText {
            bad: true
            text: root.service?.error ?? ""
        }

        SectionHeader {
            text: Tr.tr("Details")
        }

        InfoRow {
            first: true
            label: Tr.tr("Size")
            value: SettingsKit.services?.storage.size(root.part?.size ?? 0) ?? ""
        }

        InfoRow {
            visible: (root.part?.avail ?? -1) >= 0
            label: Tr.tr("Free")
            value: SettingsKit.services?.storage.size(root.part?.avail ?? 0) ?? ""
        }

        InfoRow {
            label: Tr.tr("File system")
            value: root.part?.fs || "-"
        }

        InfoRow {
            last: true
            label: Tr.tr("Device")
            value: root.part?.device ?? ""
        }
    }
}
