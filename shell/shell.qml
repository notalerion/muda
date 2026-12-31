//@ pragma UseQApplication
//@ pragma Env QS_CRASHREPORT_URL=https://github.com/notalerion/muda/issues/new
//@ pragma DefaultEnv QS_NO_RELOAD_POPUP=1
//@ pragma DefaultEnv QS_DROP_EXPENSIVE_FONTS=1
//@ pragma DefaultEnv QSG_RENDER_LOOP=threaded
//@ pragma DefaultEnv QSG_ATLAS_WIDTH=1024
//@ pragma DefaultEnv QSG_ATLAS_HEIGHT=1024
//@ pragma DefaultEnv QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000

// Two ways to the same shell (start/Main.qml):
// - MUDA_LOCAL_QML names the folder "qs" that tools/build/local-qml.py made, and all files come from there by path.
//   Qt keeps them compiled, and Quickshell does not look through every import first: half the time until the bar shows.
// - Without it Quickshell finds them itself, as it does for any config: the source folder, and MUDA_DEV with live reload.

import QtQuick
import Quickshell
//@ if !isEnvSet("MUDA_LOCAL_QML") || isEnvSet("MUDA_DEV")
import "start"
//@ endif

ShellRoot {
    id: root

    settings.watchFiles: Quickshell.env("CAELESTIA_DEV") === "1" || Quickshell.env("MUDA_DEV") === "1"

    //@ if isEnvSet("MUDA_LOCAL_QML") && !isEnvSet("MUDA_DEV")
    Loader {
        id: local

        Component.onCompleted: setSource(`file://${Quickshell.env("MUDA_LOCAL_QML")}/start/Main.qml`, { shellRoot: root })
    }

    // An empty desktop that seems to run would be the worst end: out, so that bin/muda tries the next way
    Timer {
        running: local.status === Loader.Error
        interval: 1
        onTriggered: Qt.exit(1)
    }
    //@ endif

    //@ if !isEnvSet("MUDA_LOCAL_QML") || isEnvSet("MUDA_DEV")
    Main {
        shellRoot: root
    }
    //@ endif
}
