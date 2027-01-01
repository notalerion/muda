// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at chrono-node, which knows no short forms of our three languages at once and is 30 times as long
// "dentist friday 10:30": what of a line is a day, a time or a repeat, in English, Spanish and Portuguese. The rest stays words.
.pragma library
.import "Days.js" as Days

const WEEKDAYS = [
    ["sunday", "domingo"],
    ["monday", "lunes", "segunda-feira"],
    ["tuesday", "martes", "terca-feira", "terca"],
    ["wednesday", "miercoles", "quarta-feira"],
    ["thursday", "jueves", "quinta-feira"],
    ["friday", "viernes", "sexta-feira"],
    ["saturday", "sabado"]
];
const SHORT = { pt: { segunda: 1, quarta: 3, quinta: 4, sexta: 5 }, en: { mon: 1, tue: 2, thu: 4, fri: 5 } };
const MONTHS = [
    ["january", "enero", "janeiro", "jan"], ["february", "febrero", "fevereiro", "feb", "fev"], ["march", "marzo", "marco"],
    ["april", "abril", "apr", "abr"], ["may", "mayo", "maio"], ["june", "junio", "junho", "jun"], ["july", "julio", "julho", "jul"],
    ["august", "agosto", "aug", "ago"], ["september", "septiembre", "setiembre", "setembro", "sept", "sep", "set"],
    ["october", "octubre", "outubro", "oct", "out"], ["november", "noviembre", "novembro", "nov"],
    ["december", "diciembre", "dezembro", "dec", "dic", "dez"]
];
const NEAR = [
    [2, "day after tomorrow|pasado manana|depois de amanha"], [1, "tomorrow|manana|amanha"], [0, "today|hoy|hoje"]
];
const REPEATS = [
    ["daily", "every day|daily|cada dia|todos los dias|todos os dias|diariamente"],
    ["weekly", "every week|weekly|cada semana|todas las semanas|toda semana|todas as semanas|semanalmente"],
    ["monthly", "every month|monthly|cada mes|todos los meses|todo mes|todos os meses|mensualmente|mensalmente"],
    ["yearly", "every year|yearly|annually|cada ano|todos los anos|todo ano|todos os anos|anualmente"]
];
const UNITS = [[1, "days?|dias?"], [7, "weeks?|semanas?"]];
const EVERY = "every|cada|todos los|todas las|todos os|todas as|todo|toda";
const NEXT = "next|this|proximo|proxima|este|esta|el proximo|na proxima|no proximo";
const COMING = "que viene|que vem";
const ON = "on|el|la|na|no|em|dia|el dia|no dia|the";
const AT = "at|a las|a la|as|from|de las|das";
const HALVES = "a\\.?m\\.?|p\\.?m\\.?|de la manana|de la tarde|de la noche|da manha|da tarde|da noite";

const either = words => [].concat(...words).map(w => w.replace(/-/g, "[- ]")).sort((a, b) => b.length - a.length).join("|");
const whole = body => new RegExp(`(^|[\\s,])(?:${body})(?=$|[\\s,.!?])`);
const inside = (words, word) => words.findIndex(list => list.includes(word.replace(" ", "-")));

function fold(text) {
    return Array.from({ length: text.length }, (_, i) => {
        const letter = text[i].normalize("NFD")[0].toLowerCase();
        return letter.length === 1 ? letter : text[i];
    }).join("");
}

function dayAfter(today, count) {
    const [y, m, d] = today.split("-").map(Number);
    return Days.key(new Date(y, m - 1, d + count, 12));
}

function realDay(year, month, day) {
    const at = new Date(year, month, day, 12);
    return at.getMonth() === month && at.getDate() === day ? Days.key(at) : "";
}

function dayOf(today, day, month, year) {
    if (year)
        return realDay(Number(year) < 100 ? 2000 + Number(year) : Number(year), month, day);
    const now = Number(today.slice(0, 4));
    const near = realDay(now, month, day);
    return near !== "" && near < today ? realDay(now + 1, month, day) : near || realDay(now + 1, month, day);
}

function weekday(today, wanted) {
    const [y, m, d] = today.split("-").map(Number);
    const ahead = (wanted - new Date(y, m - 1, d, 12).getDay() + 7) % 7;
    return dayAfter(today, ahead || 7);
}

function clock(hour, minute, half) {
    const h = Number(hour), m = Number(minute || 0);
    if (h > 23 || m > 59 || half && (h > 12 || h === 0))
        return "";
    const late = /^p|tarde|noche|noite/.test(half || "");
    return `${Days.two(half ? h % 12 + (late ? 12 : 0) : h)}:${Days.two(m)}`;
}

function between(from, to) {
    const minutes = at => Number(at.slice(0, 2)) * 60 + Number(at.slice(3));
    return (minutes(to) - minutes(from) + 1440) % 1440 || 1440;
}

function rules(today, lang, monthFirst) {
    const short = SHORT[lang] ?? {};
    const names = either([...WEEKDAYS, ...Object.keys(short)]);
    const number = word => word in short ? short[word] : inside(WEEKDAYS, word);
    const months = either(MONTHS);
    const month = word => inside(MONTHS, word);
    const time = "(\\d{1,2})(?:[:h](\\d{2})|h)";
    const said = date => date ? { date } : null;
    const at = (from, to) => from === "" || to === "" ? null : to === undefined ? { time: from } : { time: from, minutes: between(from, to) };
    return [
        ...REPEATS.map(([repeat, words]) => [whole(words), () => ({ repeat })]),
        [whole(`(?:${EVERY}) (${names})s?`), m => ({ repeat: "weekly", date: weekday(today, number(m[2])) })],
        [whole("(\\d{4})-(\\d{2})-(\\d{2})"), m => said(realDay(Number(m[2]), Number(m[3]) - 1, Number(m[4])))],
        [whole(`(?:(?:${ON}) )?(\\d{1,2})(?:st|nd|rd|th)?(?: (?:de|of))? (${months})(?:(?: de| of|,)? (\\d{4}))?`), m => said(dayOf(today, Number(m[2]), month(m[3]), m[4]))],
        [whole(`(?:on )?(${months}) (\\d{1,2})(?:st|nd|rd|th)?(?:,? (\\d{4}))?`), m => said(dayOf(today, Number(m[3]), month(m[2]), m[4]))],
        [whole(`(?:(?:${ON}) )?(\\d{1,2})/(\\d{1,2})(?:/(\\d{4}|\\d{2}))?`), m => {
            if (!m[4] && m[2].length + m[3].length < 3)
                return null;
            const [day, of] = monthFirst ? [m[3], m[2]] : [m[2], m[3]];
            return Number(of) < 1 || Number(of) > 12 ? null : said(dayOf(today, Number(day), Number(of) - 1, m[4]));
        }],
        [whole(`(?:(?:${AT}) )?${time}\\s*(?:-|–|to|a|as|a las)\\s*${time}`), m => at(clock(m[2], m[3]), clock(m[4], m[5]))],
        [whole(`(?:(?:${AT}) )?(\\d{1,2})(?:[:.h](\\d{2}))?\\s*(${HALVES})`), m => at(clock(m[2], m[3], m[4]))],
        [whole(`(?:(?:${AT}) )?${time}(?!\\s*[-–]\\s*\\d)`), m => at(clock(m[2], m[3]))],
        [new RegExp(`^()(\\d{1,2})\\.(\\d{2})(?=\\s)`), m => at(clock(m[2], m[3]))],
        [whole("(?:at|a las|a la|as) (\\d{1,2})(?:\\.(\\d{2}))?"), m => at(clock(m[2], m[3]))],
        [whole("(?:at )?noon|a mediodia|ao meio[- ]dia"), () => ({ time: "12:00" })],
        ...NEAR.map(([days, words]) => [whole(words), () => ({ date: dayAfter(today, days) })]),
        ...UNITS.map(([days, words]) => [whole(`(?:in|en|em|dentro de|daqui a) (\\d{1,3}) (?:${words})`), m => ({ date: dayAfter(today, Number(m[2]) * days) })]),
        [whole(`(?:(?:${ON}) )?(?:(?:${NEXT}) )?(${names})(?: (?:${COMING}))?`), m => ({ date: weekday(today, number(m[2])) })]
    ];
}

function understand(text, today, lang, monthFirst) {
    let words = text.normalize("NFC"), found = {};
    for (const [look, mean] of rules(today, lang, monthFirst)) {
        const m = look.exec(fold(words));
        const meant = m && mean(m);
        if (!meant || Object.keys(meant).some(key => key in found))
            continue;
        found = Object.assign(found, meant);
        words = words.slice(0, m.index) + " " + words.slice(m.index + m[0].length);
    }
    const title = words.replace(/\s+/g, " ").replace(/^[\s,]+|[\s,]+$/g, "").replace(/ ,/g, ",");
    return Object.assign({ title: title || text.trim() }, found);
}
