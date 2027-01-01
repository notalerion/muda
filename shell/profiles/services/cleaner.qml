// SPDX-License-Identifier: GPL-3.0-or-later
// Takes echo and noise out of a microphone, for every program that listens to it.
// From: https://docs.pipewire.org/page_module_echo_cancel.html, held as the filters of equaliser.qml
// WirePlumber puts the filter between a program and its microphone by itself. It runs only while a program listens:
// PipeWire opens the microphone for it as soon as any sound plays.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.utils
import Caelestia.I18n

Scope {
    id: root

    property var audio: null
    property string error: ""

    readonly property var microphones: root.audio?.sources.map(d => d.id) ?? []
    readonly property var heard: root.microphones.filter(id => Pipewire.linkGroups.values.some(g => [id, `muda-clean.${id}`].includes(g.source?.name) && g.target && !g.target.name.startsWith("muda-clean")))
    property var lately: []
    readonly property var running: root.microphones.filter(id => root.isOn(id) && root.lately.includes(id))

    function isOn(id: string): bool {
        return kept.values.on.includes(id);
    }

    function setOn(id: string, on: bool): void {
        root.error = "";
        kept.change({ on: [...kept.values.on.filter(each => each !== id), ...(on ? [id] : [])] });
    }

    onHeardChanged: root.keepWhileLinksChange()

    function keepWhileLinksChange(): void {
        root.lately = [...new Set([...root.lately, ...root.heard])];
        gone.restart();
    }

    Timer {
        id: gone

        interval: 2000
        onTriggered: root.lately = root.heard
    }

    Kept {
        id: kept

        name: "clean-microphones"
        folder: Paths.state
        standards: ({ on: [] })
    }

    function config(id: string): string {
        const text = JSON.stringify;
        const group = `node.link-group = ${text(`muda-clean-${id}`)}`;
        return `  { name = libpipewire-module-echo-cancel args = {
    monitor.mode = true
    capture.props = { node.name = ${text(`muda-clean-in.${id}`)} ${group} audio.position = [ MONO ] state.restore-props = false }
    source.props = {
      node.name = ${text(`muda-clean.${id}`)} media.class = Audio/Source ${group} audio.position = [ MONO ]
      node.description = ${text(Tr.tr("%1 (without echo and noise)").arg(root.audio?.device(id)?.modelData?.description || id))}
      filter.smart = true filter.smart.name = ${text(`muda-clean.${id}`)} filter.smart.target = { node.name = ${text(id)} }
      priority.session = 0 state.restore-props = false
    }
    sink.props = { node.name = ${text(`muda-clean-heard.${id}`)} ${group} state.restore-props = false }
  } }`;
    }

    Instantiator {
        model: ScriptModel {
            values: root.running
        }

        delegate: FilterProgram {
            required property string modelData

            folder: "muda-clean"
            subject: modelData
            module: root.config(modelData)
            onGaveUp: root.error = Tr.tr("Echo and noise cannot be taken out; the microphone goes on as it is")
        }
    }
}
