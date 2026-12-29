// SPDX-License-Identifier: GPL-3.0-or-later
// Daily reference rates of the European Central Bank. Asked for only when `wanted` (the Currency
// page is open), kept for a day; without a network the last ones stay, with their date.
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root

    readonly property var names: ({
        "AUD": "Australia - Dollar", "BRL": "Brazil - Real", "CAD": "Canada - Dollar", "CHF": "Switzerland - Franc", "CNY": "China - Yuan",
        "CZK": "Czech Republic - Koruna", "DKK": "Denmark - Krone", "EUR": "Europe - Euro", "GBP": "United Kingdom - Pound", "HKD": "Hong Kong SAR - Dollar",
        "HUF": "Hungary - Forint", "IDR": "Indonesia - Rupiah", "ILS": "Israel - New Shekel", "INR": "India - Rupee", "ISK": "Iceland - Krona",
        "JPY": "Japan - Yen", "KRW": "Korea - Won", "MXN": "Mexico - Peso", "MYR": "Malaysia - Ringgit", "NOK": "Norway - Krone",
        "NZD": "New Zealand - Dollar", "PHP": "Philippines - Peso", "PLN": "Poland - Zloty", "RON": "Romania - Leu", "SEK": "Sweden - Krona",
        "SGD": "Singapore - Dollar", "THB": "Thailand - Baht", "TRY": "Türkiye - Lira", "USD": "United States - Dollar", "ZAR": "South Africa - Rand"
    })
    property bool wanted: false
    property bool busy: false
    property bool failed: false
    readonly property string day: kept.day
    // [name, how many for one euro, code], as the units of the other converters
    readonly property var units: Object.keys(kept.rates).map(c => [root.names[c] ?? c, kept.rates[c], c]).sort((a, b) => a[0] < b[0] ? -1 : 1)
    property var request: null

    function look(): void {
        if (root.wanted && !root.busy && Date.now() - kept.asked > 24 * 3600 * 1000)
            root.fetch();
    }

    function fetch(): void {
        if (root.busy)
            return;
        root.busy = true;
        root.failed = false;
        const r = new XMLHttpRequest();
        root.request = r;
        r.onreadystatechange = () => {
            if (r.readyState !== XMLHttpRequest.DONE || root.request !== r)
                return;
            root.request = null;
            root.busy = false;
            root.failed = r.status !== 200 || !root.take(r.responseText);
        };
        r.open("GET", "https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml");
        r.send();
        limit.restart();
    }

    // Only codes and plain numbers are taken from the answer
    function take(text: string): bool {
        const day = text.match(/time=['"](\d{4}-\d\d-\d\d)['"]/);
        const rates = { "EUR": "1" };
        const one = /currency=['"]([A-Z]{3})['"]\s+rate=['"](\d{1,9}(?:\.\d{1,9})?)['"]/g;
        for (let m = one.exec(text); m; m = one.exec(text)) {
            if (Number(m[2]) > 0)
                rates[m[1]] = m[2];
        }
        if (!day || !rates.USD)
            return false;
        kept.rates = rates;
        kept.day = day[1];
        kept.asked = Date.now();
        file.writeAdapter();
        return true;
    }

    onWantedChanged: look()
    Component.onCompleted: look()

    Timer {
        id: limit

        interval: 15000
        onTriggered: {
            const r = root.request;
            if (!r)
                return;
            root.request = null;
            root.busy = false;
            root.failed = true;
            r.abort();
        }
    }

    FileView {
        id: file

        path: `${Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache"}/muda/rates.json`
        blockLoading: true
        printErrors: false

        JsonAdapter {
            id: kept

            property string day: ""
            property real asked: 0
            property var rates: ({})        // code -> how many for one euro, as text
        }
    }
}
