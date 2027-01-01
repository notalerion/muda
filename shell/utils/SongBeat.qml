// A player says where it is only when it is asked; what shows the place asks while it is seen
import QtQuick
import Quickshell.Services.Mpris
import Caelestia.Config

Timer {
    required property MprisPlayer song
    required property bool seen

    running: seen && (song?.isPlaying ?? false)
    interval: GlobalConfig.dashboard.mediaUpdateInterval
    triggeredOnStart: true
    repeat: true
    onTriggered: song?.positionChanged()
}
