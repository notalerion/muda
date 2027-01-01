pragma Singleton

import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.Scheme
import qs.pieces
import qs.modules.launcher

Singleton {
    id: root

    function query(typed: string): var {
        return Find.likest(vars.instances, typed.trim().slice(`${GlobalConfig.launcher.actionPrefix}scheme `.length), s => `${s.name} ${s.flavour}`);
    }

    Variants {
        id: vars

        model: {
            const list = [];
            for (const s of Colours.schemes)
                for (const f of s.flavours)
                    list.push({
                        name: s.name,
                        flavour: f.flavour,
                        modes: f.modes
                    });
            return list;
        }

        Scheme {}
    }

    component Scheme: QtObject {
        required property var modelData
        readonly property string key: `${name} ${flavour}`
        readonly property string name: modelData.name
        readonly property string flavour: modelData.flavour
        readonly property list<int> modes: modelData.modes

        function onClicked(list: AppList): void {
            Colours.setScheme(modelData.name, modelData.flavour);
            list.screenState.launcher = false;
        }
    }
}
