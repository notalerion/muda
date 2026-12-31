// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/quick/Quick.qml
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../../../styles/nothing/glyph"

Box {
    id: root

    readonly property var audio: root.services.audio
    readonly property var eq: root.services.equaliser ?? null
    readonly property var sinks: Array.from(root.audio.sinks ?? [])
    readonly property var players: Array.from(root.audio.streams ?? []).filter(s => s.plays)

    Component.onCompleted: root.eq?.hold(true)
    Component.onDestruction: root.eq?.hold(false)

    Lb {
        x: 4
        text: `${root.tr("output")} · ${root.sinks.length}`
    }

    Repeater {
        model: root.sinks

        Line {
            required property var modelData

            on: Boolean(modelData.isDefault)
            text: modelData.name
            onTapped: root.audio.setSink(modelData.id)
        }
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
                    objectProp: "id"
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
                            onTapped: root.audio.toggleStreamMute(app.modelData.id)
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
                        sign: true
                        onMoved: v => root.audio.setStreamVolume(app.modelData.id, v)
                        onSignTapped: root.audio.toggleStreamMute(app.modelData.id)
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
