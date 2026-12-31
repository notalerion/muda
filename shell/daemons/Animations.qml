import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.utils

Scope {
    FileView {
        path: `${Paths.state}/pace.json`
        atomicWrites: true
        printErrors: false
        blockWrites: true

        readonly property string pace: String(Saver.motion)
        onPaceChanged: setText(pace)
        Component.onCompleted: setText(pace)
        onSaved: Hypr.extras.message('eval require("hyprland.animations").take_pace()')
    }
}
