import QtQuick
import QtTest
import Quickshell
import "slots/bar/windows"
import "styles/windows"

ShellRoot {
    id: root

    property var calls: []

    function win(address, appId, extra) {
        return Object.assign({ address: address, title: `Title ${address}`, appId: appId, isMinimized: false, activated: false, wayland: null }, extra ?? {});
    }
    function check(what, got, wanted) {
        const a = JSON.stringify(got), b = JSON.stringify(wanted);
        console.log(a === b ? `RESULT ok    ${what}` : `RESULT FAIL  ${what}: got ${a}, wanted ${b}`);
    }
    // Everything below an item that fits
    function all(item, fits, out = []) {
        if (!item)
            return out;
        if (fits(item))
            out.push(item);
        for (const child of item.children ?? [])
            all(child, fits, out);
        return out;
    }

    QtObject {
        id: services

        property QtObject profile: QtObject { property string mode: "dark" }
        property QtObject i18n: QtObject { function tr(text) { return text; } }
        property QtObject apps: QtObject {
            property var pinnedBar: ["empty"]
            property var entries: []
            property var formatTitle: null
            function iconFor(id) { return ""; }
            function launch(id) { root.calls.push(`launch ${id}`); }
        }
        property QtObject wm: QtObject {
            property var toplevels: []
            function focusWindow(a) { root.calls.push(`focus ${a}`); }
            function restoreWindow(a) { root.calls.push(`restore ${a}`); }
            function minimizeWindow(a) { root.calls.push(`minimize ${a}`); }
            function closeWindow(a) { root.calls.push(`close ${a}`); toplevels = toplevels.filter(w => w.address !== a); }
        }
    }

    FloatingWindow {
        implicitWidth: 1000
        implicitHeight: 700

        Item {
            id: stage

            anchors.fill: parent

            Rectangle {
                anchors.fill: parent
                color: Looks.colors.bg1Base
            }
            Tasks {
                id: tasks

                bar: ({ services: services, bus: null, screenName: "", barAtBottom: true, openSlot: "", iconSize: 24, cell: 44 })
                y: 640
                height: 48
            }
            TaskPreviewList {
                id: list

                services: services
                windows: services.wm.toplevels.filter(w => w.appId === "two")
                maxWidth: 900
                width: implicitWidth
                height: implicitHeight
            }
        }
    }

    TestCase {
        id: test

        parent: stage
        name: "previews"
        when: false
    }

    Timer {
        interval: 500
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
        Looks.sync(({}), services, null);
        const popup = [...tasks.data, ...tasks.resources].find(o => o && o.tasksHovered !== undefined);
        const button = id => all(tasks, o => o.appEntry?.appId === id)[0];
        const tiles = () => all(list, o => o.windowAddress !== undefined);
        const two = [win("a", "two"), win("b", "two", { isMinimized: true })];
        services.wm.toplevels = [win("s", "one"), ...two];
        test.wait(400);

        // Opening, moving on and closing
        test.mouseMove(button("one"));
        test.wait(150);
        check("nothing opens at once", popup.visible, false);
        test.wait(500);
        check("resting on an app opens its preview", [popup.visible, popup.activeAppId], [true, "one"]);
        test.mouseMove(button("two"));
        test.wait(100);
        check("the next app shows its own at once", [popup.visible, popup.activeAppId, popup.windows.length], [true, "two", 2]);
        test.mouseMove(button("empty"));
        test.wait(100);
        check("an app without windows closes it", popup.visible, false);
        test.mouseMove(button("one"));
        test.wait(600);
        test.mouseClick(button("one"));
        check("a click on the app focuses it and closes the preview", [popup.visible, calls], [false, ["focus s"]]);
        services.wm.toplevels = [win("e", "empty"), ...two];
        test.wait(100);
        popup.show(button("empty").appEntry, button("empty"));
        test.wait(50);
        const shown = popup.visible;
        services.wm.toplevels = two;
        test.wait(50);
        check("it closes when the last window of a pinned app goes away", [shown, popup.visible], [true, false]);

        // The thumbnails
        calls = [];
        test.wait(200);
        check("one thumbnail for each window, side by side", [tiles().length, list.compact, tiles()[0].y === tiles()[1].y], [2, false, true]);
        test.mouseClick(tiles()[0], 60, 80);
        test.mouseClick(tiles()[1], 60, 80);
        check("a click focuses, or restores a minimized one", calls, ["focus a", "restore b"]);
        const first = tiles()[0];
        services.wm.toplevels = [win("a", "two", { title: "New title ".repeat(30) }), two[1]];
        test.wait(50);
        check("a new, very long title shows in the same thumbnail, no wider", [tiles()[0] === first, tiles()[0].windowTitle.startsWith("New title"), tiles()[0].width], [true, true, 218]);
        services.apps.formatTitle = (id, title) => `${id}: ${title.slice(0, 9)}`;
        check("titles follow the names the user gave to apps", tiles()[0].windowTitle, "two: New title");
        calls = [];
        test.mouseMove(stage, 990, 300);
        test.wait(100);
        const resting = tiles()[0].implicitHeight;
        test.mouseMove(tiles()[0], 60, 80);
        test.wait(200);
        if (Quickshell.env("SHOTS"))
            test.grabImage(stage).save(`${Quickshell.env("SHOTS")}/previews-dark.png`);
        check("and changes no size", tiles()[0].implicitHeight, resting);
        const cross = all(tiles()[0], o => o instanceof CloseButton)[0];
        check("the close button shows under the pointer only", [cross.visible, all(tiles()[1], o => o instanceof CloseButton)[0].visible], [true, false]);
        test.mouseClick(cross);
        test.wait(50);
        check("it closes its window and does not focus it", [calls, tiles().length], [["close a"], 1]);
        test.mouseClick(tiles()[0], 60, 80, Qt.MiddleButton);
        test.wait(50);
        check("so does a middle click", [calls, tiles().length], [["close a", "close b"], 0]);

        // Too many for the screen
        services.wm.toplevels = Array.from({ length: 12 }, (_, i) => win(`w${i}`, "two"));
        list.maxHeight = 300;
        test.wait(200);
        check("many windows become a list that fits", [list.compact, list.width <= 900, list.height, list.interactive, tiles()[1].y > tiles()[0].y], [true, true, 300, true, true]);
        const grounds = [];
        for (const mode of ["light", "dark"]) {
            services.profile.mode = mode;
            test.wait(150);
            if (Quickshell.env("SHOTS"))
                test.grabImage(stage).save(`${Quickshell.env("SHOTS")}/previews-list-${mode}.png`);
            grounds.push(Looks.colors.bg1Base.hslLightness > 0.5);
            check(`${mode}: the title is readable`, Math.abs(Looks.colors.fg1.hslLightness - Looks.colors.bg1Base.hslLightness) > 0.4, true);
        }
        check("light and dark differ", grounds, [true, false]);
    }
}
