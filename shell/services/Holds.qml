pragma Singleton
// SPDX-License-Identifier: GPL-3.0-or-later
// What a mode changes for a while and gives back: the last one who holds a thing counts, below all stands what the user had.
// New: looked at the inhibitors of logind and power-profiles-daemon (HoldProfile ends with its program, so not after a crash)

import QtQuick
import Quickshell
import qs.utils
import "holds.js" as H

// take() before the change and give() before changing back, so a shell that starts anew can still undo it. `now` is what the
// thing is at that moment: something else than was set is the choice of the user, and stays.
Singleton {
    id: root

    readonly property bool settled: kept.settled
    readonly property var things: kept.stored

    function enter(who: string): void {
        root.take(who, who, false, true);
    }

    function entered(who: string): bool {
        return root.has(who, who);
    }

    function has(who: string, thing: string): bool {
        return Boolean(H.find(root.things[thing], who));
    }

    function by(who: string): var {
        return Object.keys(root.things).filter(thing => root.has(who, thing));
    }

    function setBy(who: string, thing: string): var {
        return H.find(root.things[thing], who)?.set;
    }

    // What the user has under all who hold it
    function own(thing: string, now: var): var {
        return H.followed(root.things[thing], now).was;
    }

    function take(who: string, thing: string, now: var, set: var): void {
        kept.change({ [thing]: H.take(root.things[thing], who, now, set) });
    }

    // Begins `who` and changes what `wanted` names, noted in one write: { thing: value }. ways as in giveAll()
    function hold(who: string, ways: var, wanted: var): void {
        const things = Object.keys(wanted).filter(thing => thing in ways);
        const held = things.map(thing => ({ [thing]: H.take(root.things[thing], who, ways[thing].now(), wanted[thing]) }));
        kept.change(Object.assign({ [who]: H.take(root.things[who], who, false, true) }, ...held));
        for (const thing of things)
            ways[thing].set(wanted[thing]);
    }

    // What it has to be from now on; undefined: leave it
    function give(who: string, thing: string, now: var): var {
        if (!root.has(who, thing))
            return undefined;
        const given = H.give(root.things[thing], who, now);
        kept.change({ [thing]: given.held });
        return H.same(given.value, now) ? undefined : given.value;
    }

    // Ends what enter() or hold() began. ways: { thing: { now(), set(value) } }; what has no way here stays held
    function giveAll(who: string, ways: var): void {
        root.give(who, who, true);
        for (const thing of root.by(who).filter(t => t in ways)) {
            const way = ways[thing];
            const value = root.give(who, thing, way.now());
            if (value !== undefined)
                way.set(value);
        }
    }

    Kept {
        id: kept

        name: "holds"
        folder: Paths.state
    }
}
