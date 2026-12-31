// SPDX-License-Identifier: GPL-3.0-or-later
// A picture or film that fills this item, showing the part chosen for this screen (WallpaperFit)
import QtQuick
import Caelestia.Multimedia
import Caelestia.Scheme
import qs.services

Item {
    id: root

    property string screenName
    property string source: {
        Wallpapers.current;
        Wallpapers.screenWallpapers;
        root.height; // turning the screen can change the picture
        return DayNight.pick(Wallpapers.wallpaperForScreen(root.screenName), root.height > root.width);
    }
    property var fit: WallpaperFit.shown(root.screenName, root.source)
    property alias playing: visual.playing
    property alias unloadDelay: visual.unloadDelay
    property alias animate: visual.animate
    readonly property alias ready: visual.ready

    readonly property bool fitted: (root.fit?.aspect ?? 0) > 0 && root.width > 0 && root.height > 0
    // Size of the whole picture when it just fills the item
    readonly property real fillWidth: root.fitted ? Math.ceil(Math.max(root.width, root.height * root.fit.aspect)) : root.width
    readonly property real fillHeight: root.fitted ? Math.ceil(Math.max(root.height, root.width / root.fit.aspect)) : root.height
    readonly property real zoom: root.fitted ? Math.max(1, root.fit.zoom ?? 1) : 1
    // How much of it is outside
    readonly property real spareX: root.fillWidth * root.zoom - root.width
    readonly property real spareY: root.fillHeight * root.zoom - root.height

    clip: true

    function find(): void {
        WallpaperFit.find(root.screenName, root.source);
    }

    onSourceChanged: Qt.callLater(root.find)
    onScreenNameChanged: Qt.callLater(root.find)
    onHeightChanged: Qt.callLater(root.find) // the screen was turned

    Visual {
        id: visual

        source: root.source
        width: root.fillWidth
        height: root.fillHeight
        transformOrigin: Item.TopLeft
        scale: root.zoom // not the size: that would read the file again at each step
        x: root.fitted ? -Math.round(root.spareX * root.fit.x) : 0
        y: root.fitted ? -Math.round(root.spareY * root.fit.y) : 0
    }
}
