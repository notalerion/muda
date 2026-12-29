import QtQuick
import Quickshell
import Quickshell.Wayland

// Prints what the mouse and keyboard do, one panel per output. See `test-pointer`.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: window

        required property var modelData
        function say(what) {
            console.log(`PROBE ${modelData.name} ${what}`);
        }

        screen: modelData
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
        exclusionMode: ExclusionMode.Ignore
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: "#202020"

        Rectangle {
            x: 100
            y: 100
            width: 46
            height: 32
            color: area.pressed ? "#0000ff" : area.containsMouse ? "#00ff00" : "#ff0000"
            focus: true
            Keys.onPressed: e => window.say(`key ${e.key} ${e.modifiers}`)

            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.AllButtons
                onPressed: m => window.say(`press ${m.button} ${Math.floor(m.x)} ${Math.floor(m.y)}`)
                onReleased: m => window.say(`release ${m.button} ${Math.floor(m.x)} ${Math.floor(m.y)}`)
                onDoubleClicked: window.say("double")
                onWheel: w => window.say(`wheel ${w.angleDelta.x} ${w.angleDelta.y}`)
            }
        }
    }
}
