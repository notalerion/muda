// SPDX-License-Identifier: GPL-3.0-or-later
// The picture of the weather, from the name the weather service gives (Material Symbols)
import QtQuick
import QtQuick.Effects

Item {
    id: root

    property string name: ""
    property bool night: false
    property int size: 32
    property color color: Kit.look.fg
    readonly property string kind: /thunder|storm/.test(root.name) ? "storm" : /snow/.test(root.name) ? "snow" : /rain|drizzle|shower/.test(root.name) ? "rain" : /fog|mist/.test(root.name) ? "fog"
        : /partly/.test(root.name) ? "partly" : /clear|sunny/.test(root.name) ? "clear" : /^cloud(y)?$/.test(root.name) ? "cloudy" : "none"
    readonly property string file: ({
        fluent: ({ storm: "thunderstorm", snow: "snow", rain: "rain", fog: "cloudy", partly: root.night ? "partly-cloudy-night" : "partly-cloudy-day", clear: root.night ? "clear-night" : "sunny", cloudy: "cloudy" }),
        dots: ({ storm: "storm", snow: "snow", rain: "rain", fog: "fog", partly: "partly", clear: root.night ? "moon" : "sun", cloudy: "cloudy", none: "offline" })
    })[Kit.look.iconSet]?.[root.kind] ?? ""

    implicitWidth: root.size
    implicitHeight: root.size

    Image {
        id: picture

        anchors.fill: parent
        visible: Kit.look.iconSet === "fluent"
        source: root.file ? Qt.resolvedUrl(`weather/${Kit.look.iconSet}/${root.file}.${Kit.look.iconSet === "dots" ? "svg" : "png"}`) : ""
        sourceSize: Qt.size(root.size * 2, root.size * 2)
        mipmap: true
        asynchronous: true
    }

    MultiEffect {
        anchors.fill: picture
        visible: Kit.look.iconSet === "dots" && picture.status === Image.Ready
        source: visible ? picture : null
        brightness: 1
        colorization: 1
        colorizationColor: root.color
    }

    Glyph {
        anchors.centerIn: parent
        visible: root.file === ""
        name: root.kind === "none" ? "cloud_off" : root.night && root.kind === "clear" ? "bedtime" : root.night && root.kind === "partly" ? "partly_cloudy_night" : root.name
        size: root.size - 2
        color: root.color
    }
}
