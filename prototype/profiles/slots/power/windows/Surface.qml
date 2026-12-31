// Adapted from end-4/dots-hyprland (modules/waffle/sessionScreen/WaffleSessionScreen.qml), GPL-3.0.
import QtQuick
import "../../../styles/windows"

WPanel {
    id: root

    slot: "power"
    overBar: true
    covers: true

    view: SessionScreenContent {
        services: root.services
    }
}
