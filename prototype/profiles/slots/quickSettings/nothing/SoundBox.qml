// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/quick/Quick.qml
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.pieces
import "../../../styles/nothing/glyph"

Box {
    id: root

    readonly property var audio: root.services.audio
    readonly property var eq: root.services.equaliser ?? null
    readonly property var sinks: root.audio.sinks
    readonly property var players: root.audio.players

    readonly property var together: root.services.together ?? null

    readonly property var headset: root.services.headset ?? null

    readonly property var unheard: root.services.unheard ?? null

    Component.onCompleted: {
        root.eq?.hold(true);
        root.unheard?.hold(true);
        root.headset?.look();
    }
    Component.onDestruction: {
        root.eq?.hold(false);
        root.unheard?.hold(false);
    }

    Lb {
        x: 4
        width: parent.width - 8
        visible: text !== ""
        wrapMode: Text.WordWrap
        text: root.unheard?.text ?? ""
    }

    Wide {
        visible: text !== ""
        text: root.unheard?.press ?? ""
        onTapped: root.unheard.mend()
    }

    Lb {
        x: 4
        text: `${root.tr("output")} · ${root.sinks.length}`
    }

    Repeater {
        model: KeyedRows {
            objectProp: "id"
            rows: root.sinks
        }

        Line {
            required property var modelData

            on: modelData.isDefault
            text: modelData.name
            onTapped: modelData.use()
        }
    }

    Lb {
        x: 4
        topPadding: 6
        visible: (root.together?.others ?? []).length > 0
        text: root.tr("also play on")
    }

    Repeater {
        model: KeyedRows {
            objectProp: "id"
            rows: root.together?.others ?? []
        }

        Column {
            id: also

            required property var modelData
            readonly property bool on: root.together.isOn(modelData.id)

            width: parent?.width ?? 0
            spacing: 6

            Line {
                on: also.on
                text: also.modelData.name
                note: also.on ? root.tr("on") : root.tr("off")
                onTapped: root.together.setOn(also.modelData.id, !also.on)
            }

            Slider {
                visible: also.on
                height: 44
                color: Theme.surf("quick")
                icon: also.modelData.muted ? "\u{F075F}" : "\u{F057E}"
                value: also.modelData.muted ? 0 : also.modelData.volume
                to: root.services.audio.loudest
                sign: true
                onMoved: v => also.modelData.setVolume(v)
                onSignTapped: also.modelData.toggleMute()
            }
        }
    }

    Lb {
        x: 4
        width: parent.width - 8
        visible: text !== ""
        wrapMode: Text.WordWrap
        text: root.together?.error ?? ""
    }

    Lb {
        x: 4
        width: parent.width - 8
        visible: Boolean(root.headset?.worn)
        wrapMode: Text.WordWrap
        text: root.headset?.error || (root.headset?.state(root.headset.worn) ?? "")
    }

    Wide {
        visible: Boolean(root.headset?.offersOther)
        text: root.tr("use the microphone of this computer")
        onTapped: root.headset.useOther()
    }

    Choice {
        visible: Boolean(root.headset?.worn)
        label: root.tr("headset")
        opts: [root.tr("by itself"), root.tr("best sound"), root.tr("calls")]
        cur: root.headset?.choices.findIndex(c => c.value === root.headset.worn?.choice) ?? -1
        onPicked: i => root.headset.choose(root.headset.worn.card, root.headset.choices[i].value)
    }

    Lb {
        x: 4
        visible: root.players.length > 0
        topPadding: 6
        text: `${root.tr("programs")} · ${root.players.length}`
    }

    Flickable {
        id: apps

        readonly property real row: 68

        visible: root.players.length > 0
        width: parent.width
        height: Math.min(5, root.players.length) * apps.row
        contentHeight: root.players.length * apps.row
        interactive: contentHeight > height
        clip: interactive
        boundsBehavior: Flickable.StopAtBounds
        onContentHeightChanged: apps.contentY = Math.max(0, Math.min(apps.contentY, apps.contentHeight - apps.height))

        Column {
            Repeater {
                model: ScriptModel {
                    values: root.players
                }

                Item {
                    id: app

                    required property var modelData
                    required property int index

                    width: apps.width
                    height: apps.row

                    Rectangle {
                        y: 20
                        width: 44
                        height: 44
                        radius: 22
                        color: Theme.surf("quick")

                        AppSign {
                            anchors.centerIn: parent
                            width: 22
                            height: 22
                            names: [app.modelData.iconName]
                            role: String(root.services.apps?.identity?.(app.modelData.iconName)?.role ?? "")
                            opacity: app.modelData.muted ? 0.4 : 1
                        }

                        Tap {
                            activeFocusOnTab: false
                            onTapped: app.modelData.toggleMute()
                        }
                    }

                    Lb {
                        x: 56
                        width: parent.width - x
                        elide: Text.ElideRight
                        px: 11
                        text: app.modelData.name
                    }

                    Slider {
                        x: 52
                        y: 20
                        width: parent.width - x
                        height: 44
                        color: Theme.surf("quick")
                        icon: app.modelData.muted ? "\u{F075F}" : "\u{F057E}"
                        value: app.modelData.muted ? 0 : app.modelData.volume
                        to: root.services.audio.loudest
                        sign: true
                        onMoved: v => app.modelData.setVolume(v)
                        onSignTapped: app.modelData.toggleMute()
                        onActiveFocusChanged: {
                            if (activeFocus)
                                apps.contentY = Math.max((app.index + 1) * apps.row - apps.height, Math.min(apps.contentY, app.index * apps.row));
                        }
                    }
                }
            }
        }
    }

    Choice {
        visible: Boolean(root.eq?.available)
        label: root.tr("equaliser")
        opts: [root.tr("off"), root.eq?.presetName ?? ""]
        cur: root.eq?.on ? 1 : 0
        onPicked: i => {
            const eq = root.eq;
            if (i === 1 && eq.on) {
                const all = Array.from(eq.presets);
                const now = all.findIndex(p => p.id === eq.preset(eq.current));
                eq.pick(eq.current, all[(now + 1) % all.length].id);
            } else {
                eq.setOn(eq.current, i === 1);
            }
        }
    }

    Wide {
        text: root.tr("sound settings")
        onTapped: root.settingsRequested("audio")
    }
}
