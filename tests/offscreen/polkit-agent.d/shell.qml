import QtQuick
import Quickshell
import "services"

ShellRoot {
    id: root

    property int step: 0

    function check(what, got, wanted) {
        console.log(got === wanted ? `RESULT ok    ${what}` : `RESULT FAIL  ${what}: got ${got}, wanted ${wanted}`);
    }

    PolkitService {
        id: polkit

        polkitHostUrl: Qt.resolvedUrl("PolkitHost.qml")
        agents: ["/nowhere/agent", Quickshell.env("AGENT")]
        hostActive: true
    }

    Timer {
        interval: [600, 150, 2500, 800][root.step] ?? 100
        running: true
        repeat: true
        onTriggered: {
            root.step += 1;
            if (root.step === 1) {
                root.check("a style without a prompt: ours stays away", polkit.polkitAgent === null, true);
                polkit.hasPolkitSlot = true;
            } else if (root.step === 2) {
                root.check("ours waits until the other one has ended", polkit.polkitAgent === null, true);
            } else if (root.step === 3) {
                root.check("then it takes over", polkit.polkitAgent !== null && !polkit.polkitDisabled, true);
                polkit.hasPolkitSlot = false;
            } else {
                root.check("and leaves with the style", polkit.polkitAgent === null, true);
                console.log("RESULT done");
                Qt.quit();
            }
        }
    }
}
