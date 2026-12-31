pragma ComponentBehavior: Bound

import QtQuick

QtObject {
    id: root

    property string name: ""
    property string mode: "dark"
    property var look: ({})
    // Light or dark as the user wants it, in every style; "" is what the style ships with
    property string chosen: ""

    signal modeChangedByUser(nextMode: string)

    function setMode(nextMode) {
        if ((nextMode === "dark" || nextMode === "light") && mode !== nextMode) {
            chosen = nextMode;
            mode = nextMode;
            modeChangedByUser(nextMode);
        }
    }
}
