// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var audio: root.services?.audio ?? null

    Heading {
        page: root
        topPadding: 0
        text: root.tr("Output")
    }
    Expander {
        page: root
        open: true
        icon: "speaker"
        title: root.tr("Choose where to play sound")
        sub: (root.audio?.sinks ?? []).length > 0 ? "" : root.tr("No output device found")

        Repeater {
            model: root.audio?.sinks ?? []

            ChoiceRow {
                required property var modelData

                page: root
                name: modelData.name
                chosen: modelData.isDefault
                picture: root.devicePicture(`${modelData.id} ${modelData.name}`, "speaker")
                onPicked: root.audio.setSink(modelData.id)
            }
        }
    }
    LevelRow {
        page: root
        icon: root.audio?.muted ? "volume_off" : "volume_up"
        title: root.tr("Volume")
        enabled: (root.audio?.sinks ?? []).length > 0
        level: root.audio?.volume ?? 0
        onMoved: v => root.audio.setVolume(v)
    }
    SwitchRow {
        page: root
        icon: "volume_off"
        title: root.tr("Mute")
        enabled: (root.audio?.sinks ?? []).length > 0
        on: Boolean(root.audio?.muted)
        onMoved: root.audio.toggleMute()
    }

    Heading {
        page: root
        text: root.tr("Input")
    }
    Expander {
        page: root
        open: true
        icon: "mic"
        title: root.tr("Choose a device for speaking or recording")
        sub: (root.audio?.sources ?? []).length > 0 ? "" : root.tr("No input device found")

        Repeater {
            model: root.audio?.sources ?? []

            ChoiceRow {
                required property var modelData

                page: root
                name: modelData.name
                chosen: modelData.isDefault
                picture: root.devicePicture(`${modelData.id} ${modelData.name}`, "microphone")
                onPicked: root.audio.setSource(modelData.id)
            }
        }
    }
    LevelRow {
        page: root
        icon: root.audio?.micMuted ? "mic_off" : "mic"
        title: root.tr("Volume")
        enabled: (root.audio?.sources ?? []).length > 0
        level: root.audio?.micVolume ?? 0
        onMoved: v => root.audio.setMicVolume(v)
    }
    SwitchRow {
        page: root
        icon: "mic_off"
        title: root.tr("Mute")
        enabled: (root.audio?.sources ?? []).length > 0
        on: Boolean(root.audio?.micMuted)
        onMoved: root.audio.toggleMicMute()
    }

    Heading {
        page: root
        text: root.tr("Advanced")
    }
    LinkRow {
        page: root
        icon: "tune"
        title: root.tr("Volume mixer")
        sub: root.tr("App volume, output and input devices")
        onOpened: root.go(1044, -1)
    }
    SwitchRow {
        page: root
        icon: "graphic_eq"
        title: root.tr("Allow volume above 100%")
        sub: root.tr("Louder than intended; the sound may be distorted")
        on: (root.sys?.maxVolume ?? 1) > 1
        onMoved: v => root.sys.setMaxVolume(v ? 1.5 : 1)
    }
    LinkRow {
        page: root
        visible: Boolean(root.sys?.hasTool("pavucontrol"))
        external: true
        icon: "settings"
        title: root.tr("More sound settings")
        onOpened: root.sys.openTool("pavucontrol")
    }
}
