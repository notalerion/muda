pragma Singleton

import QtQuick
import "tongues.js" as Tongues

// The words of the installer in the chosen language. English stands in the code; %1, %2 are filled in.
QtObject {
    property string lang: "en"
    // The keyboard is used and not the mouse: show where it is
    property bool keys
    // Caps Lock as the keyboard says it; a field for a password asks, os/installer/Live.qml answers
    property bool caps
    signal capsAsked

    function tr(text: string, ...values): string {
        if (lang !== "en" && !values.length && !Tongues.words[text]) {
            const fit = Tongues.fit(text);
            if (fit)
                return tr(fit.words, ...fit.values.map(v => tr(v)));
        }
        const said = Tongues.words[text]?.[["es", "pt", "de"].indexOf(lang)] ?? text;
        return values.reduce((s, v, i) => s.split(`%${i + 1}`).join(v), said);
    }
    // Every size is written the same way everywhere
    function human(size: real): string {
        return size < 999.5e6 ? `${Math.round(size / 1e6)} MB` : size >= 999.5e9 ? `${Number((size / 1e12).toPrecision(3))} TB` : `${Math.round(size / 1e9)} GB`;
    }
}
