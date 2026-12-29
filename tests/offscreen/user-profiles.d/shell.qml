import QtQuick
import Quickshell

ShellRoot {
    id: root

    function check(what, got, wanted) {
        const a = JSON.stringify(got), b = JSON.stringify(wanted);
        console.log(a === b ? `RESULT ok    ${what}` : `RESULT FAIL  ${what}: got ${a}, wanted ${b}`);
    }

    ProfileManager {
        id: manager

        services: null
        bus: null
        engineHosts: ({ lock: null })
    }

    Timer {
        interval: 1000
        running: true
        onTriggered: {
            try {
                root.run();
            } catch (e) {
                console.log(`RESULT FAIL  ${e} ${e.stack}`);
            }
            console.log("RESULT done");
            Qt.quit();
        }
    }

    function run() {
        const all = manager.list();
        const of = name => all.find(p => p.name === name) ?? {};
        check("ours and the user's are listed", all.map(p => p.name), ["bad", "default", "mine", "nothing", "windows"]);
        if (of("windows").error)
            console.log(`RESULT note  ${of("windows").error}`);
        check("with source, state and mode", [of("mine").source, of("mine").state, of("mine").mode, of("windows").source, of("windows").state], ["user", "ok", "light", "shipped", "ok"]);
        check("a broken one has its error", [of("bad").state, of("bad").error !== ""], ["broken", true]);

        const dir = `${manager.userRoot}/profiles`;
        const read = name => manager.readFileSync(`${dir}/${name}`).text ?? "";
        const by = n => JSON.stringify({ extends: "windows", tokens: { accent: `#00000${n}` } });
        const hand = read("mine.json");
        check("saving over a hand-written one", manager.saveUserProfile("mine", by(1)).ok, true);
        check("keeps it", read("mine.json.bak"), hand);
        manager.saveUserProfile("mine", by(2));
        check("a second save leaves that copy alone", [read("mine.json") === by(2), read("mine.json.bak") === hand, read("mine.json.bak2")], [true, true, ""]);
        manager.writeFileSync(`${dir}/mine.json`, by(3)); // the user edits it meanwhile
        manager.saveUserProfile("mine", by(4));
        check("a later edit by hand gets its own copy", [read("mine.json.bak") === hand, read("mine.json.bak2") === by(3)], [true, true]);
        check("refused names", ["none", "None", "windows", "../x", ""].map(n => manager.saveUserProfile(n, by(1)).ok), [false, false, false, false, false]);
        check("refused text", ["{", "[]"].map(t => manager.saveUserProfile("other", t).ok), [false, false]);
        check("and nothing was written for them", ["none.json", "None.json", "windows.json", "other.json"].map(read), ["", "", "", ""]);
    }
}
