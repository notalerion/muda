// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/screenshots/launcher.png (a sign for programs one knows) and launcher/Launcher.qml (a sign), signs.json (finished line signs); the rest in ink by Tone
import QtQuick
import ".."

Item {
    id: root

    property var names: []
    property string role: ""
    property string picture: ""
    property bool lit: false
    property bool active: true

    readonly property var byRole: ({
        files: "\u{F024B}", "file-tools": "\u{F024B}", terminal: "\u{F018D}", settings: "\u{F0493}", "text-editor": "\u{F039E}", calculator: "\u{F00EC}",
        photos: "\u{F02E9}", video: "\u{F0567}", music: "\u{F075A}", pdf: "\u{F0219}", archives: "\u{F003C}", screenshots: "\u{F0100}",
        "task-manager": "\u{F0A07}", services: "\u{F048B}", mail: "\u{F01EE}", calendar: "\u{F00ED}", clock: "\u{F0954}",
        camera: "\u{F0100}", paint: "\u{F03D8}", disks: "\u{F02CA}", store: "\u{F04DC}", software: "\u{F049A}", restart: "\u{F0709}"
    })
    readonly property var byName: [
        [/^steam$/, "\u{F04D3}"], [/^(discord(-canary|-ptb)?|vesktop)$/, "\u{F066F}"], [/^(code|code-oss|codium|vscodium|visual-studio-code)$/, "\u{F0A1E}"],
        [/^firefox/, "\u{F0239}"], [/^google-chrome/, "\u{F02AF}"], [/^microsoft-edge/, "\u{F01E9}"], [/github/, "\u{F02A4}"],
        [/spotify/, "\u{F04C7}"], [/blender/, "\u{F00AB}"], [/docker/, "\u{F0868}"], [/whatsapp/, "\u{F05A3}"], [/slack/, "\u{F04B1}"],
        [/^vlc$/, "\u{F057C}"], [/signal/, "\u{F04A2}"], [/kodi/, "\u{F0314}"], [/^(muda-settings|systemsettings)$/, "\u{F0493}"]
    ]
    readonly property list<string> known: root.names.map(n => Signs.plain(String(n)))
    readonly property string address: String(root.picture ? "" : Theme.services?.apps?.iconForAny(root.names) ?? "")
    readonly property string drawing: root.sign !== "" ? "" : Signs.find([...root.known, Signs.plain(decodeURIComponent(root.address))])
    readonly property bool plain: root.sign === "" && root.drawing === ""
    readonly property string sign: {
        return root.byName.find(pair => root.known.some(n => pair[0].test(n)))?.[1] ?? root.byRole[root.role] ?? "";
    }

    width: 44
    height: 44

    Icon {
        anchors.centerIn: parent
        visible: root.sign !== ""
        text: root.sign
        font.pixelSize: root.width * 0.86
        color: root.lit ? Theme.ink : Theme.fg
    }

    Image {
        anchors.fill: parent
        visible: root.drawing !== ""
        source: root.active ? Signs.address(root.drawing, root.lit ? Theme.ink : Theme.fg) : ""
        sourceSize: Qt.size(Math.ceil(root.width * 2), Math.ceil(root.height * 2))
        smooth: true
        mipmap: true
    }

    Rectangle {
        anchors { fill: parent; margins: -root.width * 0.2 }
        visible: root.lit && root.plain
        radius: width / 2
        color: Theme.light ? Theme.s1 : Theme.ink
    }

    GlyphAppImage {
        anchors.fill: parent
        visible: root.plain
        active: root.active && root.plain
        services: Theme.services
        names: root.picture ? [root.picture, ...root.names] : root.names
        layer.enabled: visible
        layer.effect: Tone {}
    }
}
