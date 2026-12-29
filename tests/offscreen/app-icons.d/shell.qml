import QtQuick
import Quickshell
import "services"
import "styles/nothing" as N
import "styles/windows" as W

ShellRoot {
    id: root

    property int ticks: 0
    property var names: []
    readonly property string fixture: String(Quickshell.env("FIXTURE"))

    function check(what, got, wanted) {
        const a = JSON.stringify(got), b = JSON.stringify(wanted);
        console.log(a === b ? `RESULT ok    ${what}` : `RESULT FAIL  ${what}: got ${a}, wanted ${b}`);
    }
    function all(item, fits, out = []) {
        if (fits(item))
            out.push(item);
        for (const child of item.children ?? [])
            all(child, fits, out);
        return out;
    }
    function file(name) {
        return svc.apps.iconFor(name).split("/").pop();
    }

    QtObject {
        id: svc

        property AppsService apps: AppsService {}
        property QtObject profile: QtObject { property string mode: "dark" }
        property QtObject i18n: QtObject { function tr(t) { return t; } }
    }

    // Before the list is there: these once asked themselves for ever
    Component.onCompleted: {
        W.Looks.sync(({}), svc, null);
        const early = ["brave-browser", "vivaldi-stable", "chrome-x", "crx_x", "steam_app_1", "steam", ""].map(n => svc.apps.iconFor(n));
        check("an answer before the list is read", early.every(a => a !== ""), true);
    }

    FloatingWindow {
        implicitWidth: 1200
        implicitHeight: 900

        Flow {
            id: stage

            anchors.fill: parent

            Repeater {
                model: root.names

                Row {
                    required property string modelData

                    W.WAppIcon {
                        iconName: parent.modelData
                        tryCustomIcon: false
                        services: svc
                    }
                    N.GlyphAppIcon {
                        iconName: parent.modelData
                        services: svc
                    }
                }
            }
        }
    }

    Timer {
        interval: 500
        running: true
        repeat: true
        onTriggered: {
            root.ticks += 1;
            const ready = root.names.length > 0;
            if (!ready && (root.file("odd-ext") === "odd-lower.svg" || root.ticks > 50)) {
                const ids = DesktopEntries.applications.values.map(e => e.id);
                root.names = [...new Set([...ids, "odd-hidden", "nobody-knows-me", "/nowhere/gone.png"])];
                root.ticks = 0;
            } else if (ready && root.ticks > 4) {
                const pictures = root.all(stage, o => o.sourceSize !== undefined && o.status !== undefined);
                if (root.ticks < 30 && pictures.some(p => p.status === Image.Loading))
                    return;
                try {
                    root.run(pictures);
                } catch (e) {
                    console.log(`RESULT FAIL  ${e} ${e.stack}`);
                }
                stop();
                Quickshell.execDetached(["sh", "-c", 'printf "[Desktop Entry]\nType=Application\nName=Late\nExec=late\nIcon=odd-late\n" >"$1/data/applications/odd-late.desktop"; cp "$1/data/pixmaps/odd-pixmap.svg" "$1/data/icons/hicolor/48x48/apps/odd-late.svg"', "sh", root.fixture]);
                late.start();
            }
        }
    }

    Timer {
        id: late

        property int waited: 0

        interval: 500
        repeat: true
        onTriggered: {
            late.waited += 1;
            if (root.file("odd-late") !== "odd-late.svg" && late.waited < 40)
                return;
            root.check(`an app installed meanwhile has its icon (after ${late.waited / 2} s)`, root.file("odd-late"), "odd-late.svg");
            console.log("RESULT done");
            Qt.quit();
        }
    }

    function run(pictures) {
        const bad = pictures.filter(p => p.visible && p.status !== Image.Ready).map(p => String(p.source));
        check(`${root.names.length} applications, two styles: all have a picture`, [pictures.length >= root.names.length * 2, bad], [true, []]);
        const generic = svc.apps.genericIcon;
        const neutral = root.names.filter(n => svc.apps.iconFor(n) === generic);
        console.log(`RESULT note  neutral picture: ${neutral.join(" ")}`);
        check("few are neutral", neutral.length < 8, true);
        check("written another way: case, extension, last part, class", ["Odd-Lower", "odd-ext", "lower", "OddClass", "Odd Lower"].map(file), ["odd-lower.svg", "odd-lower.svg", "odd-lower.svg", "odd-class.svg", "odd-lower.svg"]);
        check("another theme, pixmaps, a path with odd letters", ["odd-other", "odd-pix", "odd-abs"].map(n => decodeURIComponent(file(n))), ["odd-other-theme.svg", "odd-pixmap.svg", "ä b#1.svg"]);
        check("web app and Steam game", ["crx_abc", "chrome-abc-Default", "steam_app_440"].map(file), ["web-app.svg", "web-app.svg", "steam_icon_440.svg"]);
        check("unknown, gone and no icon are neutral", ["nobody-knows-me", "odd-gone", "odd-none"].map(n => svc.apps.iconFor(n) === generic), [true, true, true]);
        check("no address of the network", svc.apps.iconFor("https://example.org/x.png") === generic, true);
        check("a tray icon with its own folder stays as sent", svc.apps.iconForTray({ icon: "image://icon/a?path=/opt/a" }), "image://icon/a?path=/opt/a");
        check("a tray icon no theme has takes that of the app", svc.apps.iconForTray({ icon: "image://icon/none-such", id: "odd-ext" }).split("/").pop(), "odd-lower.svg");
    }
}
