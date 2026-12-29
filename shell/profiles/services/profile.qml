pragma ComponentBehavior: Bound

import QtQuick

QtObject {
    id: root

    property string name: ""
    property string mode: "dark"

    signal modeChangedByUser(nextMode: string)

    function setMode(nextMode) {
        if ((nextMode === "dark" || nextMode === "light") && mode !== nextMode) {
            mode = nextMode;
            modeChangedByUser(nextMode);
        }
    }
}
