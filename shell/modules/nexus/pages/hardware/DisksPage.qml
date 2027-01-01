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

// Every disk with its volumes. It opens, closes and names them; what can be taken out has its button to format
PageBase {
    id: root

    readonly property var service: SettingsKit.services?.disks ?? null
    readonly property var disks: root.service?.disks ?? []

    function size(bytes: real): string {
        return SettingsKit.services?.storage.size(bytes) ?? "";
    }

    function called(part: var): string {
        return part.free ? Tr.tr("Free space") : part.label || part.kind || (part.swap ? Tr.tr("Swap") : part.device);
    }

    title: Tr.tr("Disks")
    isSubPage: true
    Component.onCompleted: {
        root.service?.hold(true);
        SettingsData.holdDisks(true);
    }
    Component.onDestruction: {
        root.service?.hold(false);
        SettingsData.holdDisks(false);
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        NoteText {
            text: !root.service?.ready ? Tr.tr("One moment...") : root.service.missing ? Tr.tr("Disks need the package udisks2 and the module disk-management; one of them is not there or does not run.") : ""
        }

        Repeater {
            model: root.service?.missing ? SettingsData.disks : []

            InfoRow {
                required property var modelData
                required property int index

                first: index === 0
                last: index === SettingsData.disks.length - 1
                label: modelData.mount
                value: modelData.text
            }
        }

        Repeater {
            model: root.disks

            ColumnLayout {
                id: disk

                required property var modelData
                required property int index

                Layout.fillWidth: true
                spacing: parent?.spacing ?? 0

                SectionHeader {
                    first: disk.index === 0
                    text: [disk.modelData.name || disk.modelData.device, root.size(disk.modelData.size), disk.modelData.kind === "removable" ? Tr.tr("Removable") : ""].filter(Boolean).join(" • ")
                }

                ConnectedRect {
                    useKitChrome: true
                    Layout.fillWidth: true
                    first: true
                    last: disk.modelData.parts.length === 0
                    implicitHeight: Tokens.padding.large * 3

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: Tokens.padding.large
                        spacing: Tokens.spacing.extraSmall / 2

                        Repeater {
                            model: disk.modelData.parts

                            LevelBar {
                                id: piece

                                required property var modelData

                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                // A small one is still seen
                                Layout.preferredWidth: Math.max(0.02, piece.modelData.size / disk.modelData.size) * 1000
                                Layout.minimumWidth: Tokens.padding.small
                                empty: piece.modelData.free
                                level: piece.modelData.avail >= 0 ? 1 - piece.modelData.avail / piece.modelData.size : 0
                            }
                        }
                    }
                }

                Repeater {
                    model: disk.modelData.parts

                    RowButton {
                        id: part

                        required property var modelData
                        required property int index

                        last: disk.modelData.refused !== "" && part.index === disk.modelData.parts.length - 1
                        icon: part.modelData.free ? "check_box_outline_blank" : part.modelData.locked ? "lock" : part.modelData.system ? "computer" : part.modelData.swap ? "swap_horiz" : "hard_drive"
                        text: root.called(part.modelData)
                        subtext: [root.size(part.modelData.size), part.modelData.avail >= 0 ? Tr.tr("%1 free").arg(root.size(part.modelData.avail)) : "", part.modelData.fs, part.modelData.mounts[0]].filter(Boolean).join(" • ")
                        trailingIcon: part.modelData.free ? "" : "chevron_right"
                        plainEnd: part.modelData.free
                        disabled: part.modelData.free
                        onClicked: {
                            root.nState.selectedVolume = part.modelData.key;
                            root.nState.openSubPage("hardware/VolumePage.qml");
                        }
                    }
                }

                RowButton {
                    visible: disk.modelData.refused === ""
                    last: true
                    icon: "cleaning_services"
                    text: Tr.tr("Format...")
                    subtext: Tr.tr("Deletes everything on it and makes it ready for new files")
                    onClicked: root.service.format(disk.modelData.id)
                }
            }
        }

        NoteText {
            text: root.disks.length > 0 ? Tr.tr("Only what can be taken out is formatted here. Deleting and resizing: not yet.") : ""
        }
    }
}
