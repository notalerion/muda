pragma ComponentBehavior: Bound

import QtQuick
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.profiles.services
import qs.services

// TODO: handle this better later

Item {
    id: model

    property alias visibleModel: visibleModel
    property string activeLabel: ""
    property int activeIndex: -1
    property var _xkbMap: ({})
    property bool _notifiedLimit: false

    function start() {
        readNames(["base", "evdev"]);
        _read();
    }

    function refresh() {
        _notifiedLimit = false;
        _read();
    }

    function switchTo(idx) {
        Hypr.extras.batchRequest([`switchxkblayout all ${idx}`, "j/devices"], (done, devices) => _setActive(devices));
    }

    function _keyboard(devices) {
        return devices.keyboards?.find(k => k.main) ?? devices.keyboards?.[0];
    }

    function _read() {
        Hypr.extras.batchRequest(["j/getoption input:kb_layout", "j/devices"], (option, devices) => {
            const raw = String(option.str || option.value || _keyboard(devices)?.layout || "").trim();
            if (raw.length)
                _setLayouts(raw);
            _setActive(devices);
        });
    }

    function _readActive() {
        Hypr.extras.batchRequest(["j/devices"], devices => _setActive(devices));
    }

    function _setActive(devices) {
        activeIndex = Math.max(-1, _keyboard(devices)?.active_layout_index ?? -1);
        activeLabel = activeIndex >= 0 && activeIndex < layoutsModel.count ? layoutsModel.get(activeIndex).label : "";
        _rebuildVisible();
    }

    function readNames(rules) {
        const [rule, ...others] = rules;
        names.call(["--xpath", "//layout/configItem[name and description]", `/usr/share/X11/xkb/rules/${rule}.xml`], said => {
            if (said.ok)
                _buildXmlMap(said.text);
            else if (others.length > 0)
                readNames(others);
        });
    }

    function _buildXmlMap(xml) {
        const map = {};

        const re = /<name>\s*([^<]+?)\s*<\/name>[\s\S]*?<description>\s*([^<]+?)\s*<\/description>/g;

        let m;
        while ((m = re.exec(xml)) !== null) {
            const code = (m[1] || "").trim();
            const desc = (m[2] || "").trim();
            if (!code || !desc)
                continue;
            map[code] = _short(desc);
        }

        if (Object.keys(map).length === 0)
            return;

        _xkbMap = map;

        if (layoutsModel.count > 0) {
            const tmp = [];
            for (let i = 0; i < layoutsModel.count; i++) {
                const it = layoutsModel.get(i);
                tmp.push({
                    layoutIndex: it.layoutIndex,
                    token: it.token,
                    label: _pretty(it.token)
                });
            }
            layoutsModel.clear();
            tmp.forEach(t => layoutsModel.append(t));
            _readActive();
        }
    }

    function _short(desc) {
        const m = desc.match(/^(.*)\((.*)\)$/);
        if (!m)
            return desc;
        const lang = m[1].trim();
        const region = m[2].trim();
        const code = (region.split(/[,\s-]/)[0] || region).slice(0, 2).toUpperCase();
        // TRANSLATORS: %1 = language, %2 = layout code
        return Tr.trCtx("%1 (%2)", "keyboard layout language and code").arg(lang).arg(code);
    }

    function _setLayouts(raw) {
        const parts = raw.split(",").map(s => s.trim()).filter(Boolean);
        layoutsModel.clear();

        const seen = new Set();
        let idx = 0;

        for (const p of parts) {
            if (seen.has(p))
                continue;
            seen.add(p);
            layoutsModel.append({
                layoutIndex: idx,
                token: p,
                label: _pretty(p)
            });
            idx++;
        }
    }

    function _rebuildVisible() {
        visibleModel.clear();

        let arr = [];
        for (let i = 0; i < layoutsModel.count; i++)
            arr.push(layoutsModel.get(i));

        arr = arr.filter(i => i.layoutIndex !== activeIndex);
        arr.forEach(i => visibleModel.append(i));

        if (!GlobalConfig.utilities.toasts.kbLimit)
            return;

        if (layoutsModel.count > 4) {
            Toaster.toast(Tr.tr("Keyboard layout limit"), Tr.tr("XKB supports only 4 layouts at a time"), "warning");
        }
    }

    function _pretty(token) {
        const code = token.replace(/\(.*\)$/, "").trim();
        if (_xkbMap[code])
            // TRANSLATORS: %1 = layout code, %2 = layout name
            return Tr.trCtx("%1 - %2", "keyboard layout code and name").arg(code.toUpperCase()).arg(_xkbMap[code]);
        // TRANSLATORS: %1 = layout code, %2 = layout name
        return Tr.trCtx("%1 - %2", "keyboard layout code and name").arg(code.toUpperCase()).arg(code);
    }

    visible: false

    ListModel {
        id: visibleModel
    }

    ListModel {
        id: layoutsModel
    }

    HelperProcess {
        id: names

        script: "xmllint"
        text: true
    }
}
