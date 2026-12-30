// SPDX-License-Identifier: GPL-3.0-or-later
// One matter at a time, the most urgent of the whole computer; with none it sleeps (kit/shaders/alerion-herald.frag).
// A click goes there, a right click puts it off until tomorrow
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    property var agents: []
    property var broken: []
    property var asked: []
    readonly property var updates: root.w.services.updates
    readonly property string today: Qt.formatDate(new Date(), "yyyy-MM-dd")
    readonly property var matters: {
        const s = root.w.settings, out = [], t = root.w.tr;
        for (const a of s.agents ? root.agents.filter(a => a.state === "waits") : [])
            out.push({ id: `agent:${a.pid}:${a.since}`, tone: "#ff2f92", words: t("%1 waits for your answer").arg(a.name), go: () => root.w.ask(["show", String(a.pid), a.pane], 0, () => {}) });
        for (const b of power.item?.low ?? [])
            out.push({ id: `battery:${b.name}`, tone: "#ff8a1f", words: t("%1 is almost empty").arg(b.name), go: () => {} });
        if (s.system && root.broken.length > 0)
            out.push({ id: `failed:${root.broken.join()}`, tone: "#ff3b3b", words: root.broken.length > 1 ? t("%1 services have failed").arg(root.broken.length) : t("%1 has failed").arg(root.broken[0].replace(/\.service$/, "")), go: () => root.w.ask(["services"], 0, () => {}) });
        for (const r of s.reviews ? root.asked : [])
            out.push({ id: `review:${r.url}`, tone: "#22c7d6", words: t("Review: %1").arg(r.title), go: () => root.w.openLink(r.url) });
        if (s.system && root.updates?.restart?.need)
            out.push({ id: "restart", tone: "#8a6bff", words: t("A restart finishes the updates"), go: () => root.updates?.showInMenu() });
        return out;
    }
    readonly property var one: root.matters.find(m => root.w.store.later?.[m.id] !== root.today) ?? null

    function local(): void {
        if (root.w.settings.agents)
            root.w.ask(["agents"], 1, said => root.agents = said.list ?? []);
    }

    function rest(): void {
        if (root.w.settings.system)
            root.w.ask(["failed"], 60, said => root.broken = said.list ?? []);
        if (root.w.settings.reviews)
            root.w.ask(["reviews"], 280, said => root.asked = said.list ?? []);
    }

    function later(): void {
        const kept = {};
        for (const id in root.w.store.later ?? {}) // only today's
            if (root.w.store.later[id] === root.today)
                kept[id] = root.today;
        kept[root.one.id] = root.today;
        root.w.save({ later: kept });
    }

    Timer {
        running: root.w.live
        repeat: true
        triggeredOnStart: true
        interval: 15000
        onTriggered: root.local()
    }
    Timer {
        running: root.w.live
        repeat: true
        triggeredOnStart: true
        interval: 300000
        onTriggered: root.rest()
    }
    Loader {
        id: power

        source: "Low.qml"
    }
    Boil {
        id: boil

        w: root.w
    }

    ShaderEffect {
        id: mask

        property real awake: root.one ? 1 : 0
        property real drawing: boil.step
        property color signal: root.one?.tone ?? "#8a6bff"
        property vector2d size: Qt.vector2d(300, 330)

        width: 300
        height: 330
        fragmentShader: Qt.resolvedUrl("shaders/alerion-herald.frag.qsb")
        layer.enabled: visible
        layer.smooth: true
        layer.textureSize: Qt.size(Math.max(1, Math.ceil(width * (root.w.pixelScale || 1))), Math.max(1, Math.ceil(height * (root.w.pixelScale || 1))))
    }

    // What it says, on a stroke of the brush
    ShaderEffect {
        property real drawing: boil.step
        property color signal: root.one?.tone ?? "#8a6bff"
        property vector2d size: Qt.vector2d(300, 74)

        visible: root.one !== null
        y: 318
        width: 300
        height: 74
        fragmentShader: Qt.resolvedUrl("shaders/alerion-stroke.frag.qsb")
        layer.enabled: visible
        layer.smooth: true
        layer.textureSize: Qt.size(Math.max(1, Math.ceil(width * (root.w.pixelScale || 1))), Math.max(1, Math.ceil(height * (root.w.pixelScale || 1))))
    }
    Ink {
        visible: root.one !== null
        x: 26
        y: 326
        width: 248
        height: 56
        face: "tech"
        px: 21
        lineHeight: 0.86
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        wrapMode: Text.Wrap
        maximumLineCount: 2
        fontSizeMode: Text.Fit
        minimumPixelSize: 15
        tone: "#fff4e4"
        text: root.one?.words ?? ""
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.one !== null
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => mouse.button === Qt.RightButton ? root.later() : root.one.go()
    }
}
