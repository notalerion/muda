import QtQuick
import QtTest
import Quickshell
import "slots/bar/windows"
import "slots/snap/windows"
import "styles/windows"

ShellRoot {
    id: root

    property var calls: []

    function check(what, got, wanted) {
        const a = JSON.stringify(got), b = JSON.stringify(wanted);
        console.log(a === b ? `RESULT ok    ${what}` : `RESULT FAIL  ${what}: got ${a}, wanted ${b}`);
    }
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
        property QtObject session: QtObject { property bool locked: false }
        property QtObject i18n: QtObject { function tr(text) { return text; } }
        property QtObject wm: QtObject {
            function toggleMaximizeWindow(a) { root.calls.push(`maximize ${a}`); }
            function minimizeWindow(a) { root.calls.push(`minimize ${a}`); }
            function closeWindow(a) { root.calls.push(`close ${a}`); }
        }
    }

    QtObject {
        id: bus

        signal event(topic: string, screenName: string, payload: var)
    }

    TitleBarMenu {
        id: titleMenu

        services: services
        bus: bus
        implicitWidth: 800
        implicitHeight: 600
    }

    FloatingWindow {
        implicitWidth: 800
        implicitHeight: 600

        Item {
            id: stage

            anchors.fill: parent

            Item {
                id: button

                y: 550
                width: 44
                height: 48

                BarMenu {
                    id: barMenu

                    anchorItem: button
                    model: [
                        { iconName: "pin", text: "Pin to taskbar", action: () => root.calls.push("pin") },
                        { text: "No icon", action: () => {} },
                        { type: "separator" },
                        { iconName: "dismiss", text: "Close window", action: () => root.calls.push("closed") }
                    ]
                }
            }
        }
    }

    TestCase {
        id: test

        parent: stage
        name: "menus"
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
        Looks.sync(({}), services, bus);
        const holder = titleMenu.contentItem;
        const top = () => { let i = holder; while (i.parent) i = i.parent; return i; };
        const rows = () => all(top(), o => o instanceof WMenuItem);
        const row = text => rows().find(r => r.text === text);
        const at = item => { const p = item.mapToItem(top(), 0, 0); return [p.x, p.y, item.width, item.height]; };
        const ask = request => { bus.event(`window.menu ${request}`, "", null); test.wait(400); };

        bus.event("window.menu 0xa,5000,5000,0", "", null);
        check("another output's request is not for this one", titleMenu.visible, false);
        bus.event("altTab.next", "", null);
        check("other messages do not open it", titleMenu.visible, false);

        ask("0xa,100,80,0");
        check("a request opens it", [titleMenu.visible, rows().map(r => [r.text, r.enabled])],
            [true, [["Restore", false], ["Minimize", true], ["Maximize", true], ["Close", true]]]);
        const width = row("Close").width;
        check("rows are 32 px apart, 3 px inside the pointer's corner; the line takes 3", rows().map(r => at(r)),
            [[101, 83, width, 32], [101, 115, width, 32], [101, 147, width, 32], [101, 182, width, 32]]);
        const icon = all(row("Close"), o => o instanceof FluentIcon)[0];
        check("16 px icons, 15 px from the edge", at(icon), [116, 190, 16, 16]);

        for (const mode of ["light", "dark"]) {
            services.profile.mode = mode;
            test.mouseMove(row("Minimize"), 30, 15);
            test.wait(250);
            check(`${mode}: hover colour`, String(row("Minimize").color), mode === "dark" ? "#0fffffff" : "#09000000");
            if (Quickshell.env("SHOTS"))
                test.grabImage(top()).save(`${Quickshell.env("SHOTS")}/menus-title-${mode}.png`);
        }

        test.mouseClick(row("Restore"));
        check("a grey row does nothing", [calls, titleMenu.visible], [[], true]);
        test.mouseClick(row("Minimize"));
        test.wait(400);
        check("Minimize acts on the window and closes the menu", [calls, titleMenu.visible], [["minimize 0xa"], false]);
        calls = [];
        ask("0xb,100,80,1");
        check("a maximized window can be restored, not maximized", [row("Restore").enabled, row("Maximize").enabled], [true, false]);
        test.mouseClick(row("Restore"));
        test.wait(400);
        ask("0xc,100,80,0");
        test.mouseClick(row("Close"));
        test.wait(400);
        check("Restore and Close act on their own window", calls, ["maximize 0xb", "close 0xc"]);
        ask("0xa,100,80,0");
        test.mouseClick(top(), 700, 500);
        test.wait(400);
        check("a click elsewhere closes it", titleMenu.visible, false);
        ask("0xa,790,590,0");
        const last = at(row("Close"));
        check("at the corner it stays on the screen", [last[0] + last[2] <= 800, last[1] + last[3] <= 600], [true, true]);
        services.session.locked = true;
        test.wait(50);
        check("locking closes it", titleMenu.visible, false);

        calls = [];
        barMenu.open();
        test.wait(400);
        const barRows = all(barMenu.contentItem, o => o instanceof WMenuItem && o.visible);
        check("taskbar menu: the same rows", barRows.map(r => [r.text, r.height]), [["Pin to taskbar", 32], ["No icon", 32], ["Close window", 32]]);
        const text = r => all(r, o => o instanceof WText)[0].mapToItem(r, 0, 0).x;
        check("texts in line, with and without icon", barRows.map(text), [43, 43, 43]);
        if (Quickshell.env("SHOTS"))
            test.grabImage(barMenu.contentItem.parent).save(`${Quickshell.env("SHOTS")}/menus-bar.png`);
        test.mouseClick(barRows[2]);
        test.wait(400);
        check("a click runs it and closes the menu", [calls, barMenu.active], [["closed"], false]);
    }
}
