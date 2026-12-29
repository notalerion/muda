// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var audio: root.services?.audio ?? null
    readonly property var sound: root.services?.sound ?? null
    property var held: null

    onSoundChanged: {
        if (root.sound && !root.held) {
            root.held = root.sound;
            root.held.hold(true);
        }
    }
    Component.onDestruction: root.held?.hold(false)

    function properties(id: string): void {
        root.sound.shown = id;
        root.go(1047, -1);
    }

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
                leads: true
                onPicked: root.audio.setSink(modelData.id)
                onOpened: root.properties(modelData.id)
            }
        }
        Repeater {
            model: (root.sound?.off ?? []).filter(d => d.kind === "out")

            OffRow {}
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
                leads: true
                onPicked: root.audio.setSource(modelData.id)
                onOpened: root.properties(modelData.id)
            }
        }
        Repeater {
            model: (root.sound?.off ?? []).filter(d => d.kind === "in")

            OffRow {}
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

    ErrorLabel {
        page: root
        text: root.sound?.error ?? ""
    }

    // A device that is switched off: only its name and the way back
    component OffRow: InnerRow {
        id: offRow

        required property var modelData

        page: root
        height: 60
        title: offRow.modelData.name
        sub: root.tr("Not allowed")

        PushButton {
            page: root
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            text: root.tr("Allow")
            onClicked: root.sound.allow(offRow.modelData.card, offRow.modelData.kind, true)
        }
    }
}
