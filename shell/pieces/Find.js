// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at fzf and fuzzysort, which miss a wrong letter; a list keeps its own order.
// From: https://github.com/ajitid/fzf-for-js, likeness(): its scores. BSD-3-Clause, Copyright (c) 2021, Ajit; the licence is in docs/licences/fzf-for-js.txt
.pragma library

// Not \\p{L}: Qt's engine takes it and finds nothing (asked with qml6)
const BETWEEN_WORDS = /[\s!-\/:-@\[-`{-~\u00a0-\u00bf\u2000-\u206f\u3000-\u303f]+/g;
const FORGIVEN_FROM = 5;
const LETTERS_LEFT = 3;

function plain(text) {
    const low = String(text ?? "").toLowerCase();
    return /^[\x00-\x7f]*$/.test(low) ? low : low.normalize("NFD").replace(/[\u0300-\u036f]/g, "");
}

function wordsOf(text) {
    return plain(text).split(/\s+/).filter(Boolean);
}

function holds(text, word) {
    return text.includes(word);
}

function begins(text, word) {
    return ` ${text}`.includes(` ${word}`) || ` ${text.replace(BETWEEN_WORDS, " ")}`.includes(` ${word}`);
}

function beginsButForOneLetter(word, typed) {
    let i = 0;
    while (i < typed.length && word[i] === typed[i])
        i++;
    const wrong = word.slice(i + 1).startsWith(typed.slice(i + 1));
    const missing = word.slice(i + 1).startsWith(typed.slice(i));
    const tooMany = word.slice(i).startsWith(typed.slice(i + 1));
    const swapped = word[i] === typed[i + 1] && word[i + 1] === typed[i] && word.slice(i + 2).startsWith(typed.slice(i + 2));
    return i === typed.length || wrong || missing || tooMany || swapped;
}

function withoutRepeats(word) {
    return word.replace(/(.)\1+/g, "$1");
}

function beginsButForRepeats(word, typed) {
    const once = withoutRepeats(typed);
    return once.length >= LETTERS_LEFT && withoutRepeats(word).startsWith(once);
}

function forgives(text, word) {
    return word.length >= FORGIVEN_FROM && !/\d/.test(word) && text.split(BETWEEN_WORDS).some(w => beginsButForOneLetter(w, word) || beginsButForRepeats(w, word));
}

function having(list, typed, textOf, fits) {
    const all = Array.from(list ?? []), words = wordsOf(typed);
    if (words.length === 0)
        return all;
    const texts = all.map(e => plain(textOf(e)));
    const kept = test => all.filter((e, i) => words.every(w => test(texts[i], w)));
    const exact = kept(fits);
    return exact.length > 0 ? exact : kept((text, w) => fits(text, w) || forgives(text, w));
}

// The entries that have every typed word, in the order of the list. Only when there is none: those with one typing error in a word, or with letters repeated
function find(list, typed, textOf) {
    return having(list, typed, textOf, holds);
}

// The same, but a typed word must begin a word of the entry
function findBeginning(list, typed, textOf) {
    return having(list, typed, textOf, begins);
}

// The same as find; first those with a name (one, or a list of them) that is what was typed, then that begins with it, then that has it
function findBest(list, typed, namesOf, textOf) {
    const whole = wordsOf(typed).join(" ");
    if (whole === "")
        return Array.from(list ?? []);
    const wholeOnce = withoutRepeats(whole);
    const rankOf = (name, wanted) => name === wanted ? 0 : name.startsWith(wanted) ? 1 : name.includes(wanted) ? 2 : 3;
    const oneLetterOff = name => whole.length >= FORGIVEN_FROM && beginsButForOneLetter(name, whole);
    const nearest = name => rankOf(name, whole) < 3 ? rankOf(name, whole) : 3 + Math.min(rankOf(withoutRepeats(name), wholeOnce), oneLetterOff(name) ? 1 : 3);
    const best = e => Math.min(...[].concat(namesOf(e)).map(name => nearest(plain(name))));
    return find(list, typed, textOf ?? namesOf).map(e => ({ e, rank: best(e) })).sort((a, b) => a.rank - b.rank).map(r => r.e);
}

const OTHER = 0, SMALL = 1, CAPITAL = 2, NUMBER = 3;

function kindOf(letter) {
    return letter >= "0" && letter <= "9" ? NUMBER : letter !== letter.toUpperCase() ? SMALL : letter !== letter.toLowerCase() ? CAPITAL : OTHER;
}

function bonusOf(before, now) {
    return now === OTHER || before === OTHER ? 8 : before === SMALL && now === CAPITAL || before !== NUMBER && now === NUMBER ? 7 : 0;
}

const UNDIVIDED = { "\u0131": "i", "\u0142": "l", "\u0141": "L", "\u00f8": "o", "\u00d8": "O", "\u0111": "d", "\u0110": "D" };

function lettersOf(text, small) {
    return text.normalize().split("").map(c => {
        const bare = c <= "\x7f" ? c : UNDIVIDED[c] ?? c.normalize("NFD").replace(/[\u0300-\u036f]+$/, "");
        return small ? bare.toLowerCase() : bare;
    });
}

function inOrder(letters, wanted) {
    let at = -1;
    return wanted.every(letter => (at = letters.indexOf(letter, at + 1)) >= 0);
}

function likeness(text, typed) {
    const letters = lettersOf(text, typed === typed.toLowerCase()), wanted = lettersOf(typed, false);
    if (!inOrder(letters, wanted))
        return 0;
    const kinds = text.normalize().split("").map(kindOf);
    const bonus = kinds.map((kind, i) => bonusOf(i > 0 ? kinds[i - 1] : OTHER, kind));
    const last = letters.lastIndexOf(wanted[wanted.length - 1]);
    let scores = [], runs = [], from = -1;
    for (const [row, letter] of wanted.entries()) {
        from = letters.indexOf(letter, from + 1);
        const nextScores = [], nextRuns = [];
        let inGap = false;
        for (let i = from; i <= last; i++) {
            const skipped = (nextScores[i - 1] ?? 0) - (inGap ? 1 : 3);
            let hit = 0, run = 0;
            if (letters[i] === letter && row === 0) {
                hit = 16 + 2 * bonus[i];
                run = 1;
            } else if (letters[i] === letter) {
                run = bonus[i] === 8 ? 1 : (runs[i - 1] ?? 0) + 1;
                const inRun = run > 1 ? Math.max(bonus[i], 4, bonus[i - run + 1]) : bonus[i];
                hit = (scores[i - 1] ?? 0) + 16;
                if (hit + inRun < skipped)
                    run = 0;
                hit += run === 0 ? bonus[i] : inRun;
            }
            inGap = row === 0 ? run === 0 : hit < skipped;
            nextScores[i] = Math.max(hit, row === 0 && run === 1 ? 0 : skipped, 0);
            nextRuns[i] = run;
        }
        [scores, runs] = [nextScores, nextRuns];
    }
    return scores.reduce((most, score) => Math.max(most, score), 0);
}

function likest(list, typed, textOf) {
    const all = Array.from(list ?? []), whole = String(typed ?? "").trim().replace(/\s+/g, " ");
    if (whole === "")
        return all;
    const hits = all.map(e => ({ e, text: String(textOf(e) ?? "") })).map(({ e, text }, at) => ({ e, at, score: likeness(text, whole), length: text.trim().length })).filter(hit => hit.score > 0);
    return hits.length > 0 ? hits.sort((a, b) => b.score - a.score || a.length - b.length || a.at - b.at).map(hit => hit.e) : find(all, typed, textOf);
}

function placesOf(text, typed) {
    const at = text.indexOf(typed), places = [];
    if (at >= 0)
        return Array.from(typed, (letter, i) => at + i);
    for (const letter of typed) {
        const next = text.indexOf(letter, places.length > 0 ? places[places.length - 1] + 1 : 0);
        if (next < 0)
            return [];
        places.push(next);
    }
    return places;
}
