// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at SettingsMenu of Kirigami and the rows of this folder. Rows of a Group, each one an entry of `table`:
//   { text, about, icon, key }                     a switch; `ticks`: a box to tick in its place
//   { text, about, icon, key, from, to, step }     a number; `shows`: what the stored one is multiplied with to be read
//   { text, icon, key, low, high, step }           a slider; `words(value)`: what stands at its end, without it the percent of its way;
//                                                  `beyond`: how far it goes past `high`, which is 1
//   { text, about, icon, key, choices, otherwise } a choice of [{ text, value, icon }]; `otherwise`: words for a value not in it;
//                                                  `above`: its list opens upwards; `spread`: all of them in sight;
//                                                  `long`: a list to search in, the table needs its `page`
//   { text, about, hint, key, most, small }        words to type, kept when one leaves them; with `take(words)` in place of `key`
//                                                  Enter gives them away, and `wrong` is said where it answers false; `typing(words)`
//                                                  hears each letter; `asks`: it has the keyboard as soon as it is there
//   { text, about, icon, value | actions }         only tells; `picture`: in place of the icon; `level`: how full, 0 to 1
//   { text, about, icon, page | open }             leads to a file of pages/, or calls
//   { text, about, icon, run }                     a button; `end`: the icon at its end; `plain`: nothing at its end
//   { text, about, icon, sure, run }               a button that asks `sure` first; `of`: what it is about, another one is asked anew;
//                                                  `calm`: nothing is lost by it, its icon is not red
//   { note, bad }                                  a sentence
//   { each, row }                                  a row for each thing of a list: `row(thing, at)` is an entry. It is known by its `id`,
//                                                  without one by its `text`, and stays the same when others come and go
// `key` is a path in the configuration, for all screens at once with `everywhere`, or a name in `values`, which `keep(key, value)`
// writes; what is kept elsewhere has `get` and `set` in its place. `shown` and `off` say whether a row is there and can be used.
// A field that changes while the page is open is a function: the table itself stays, and with it the rows
pragma ComponentBehavior: Bound

import QtQuick
import Qt.labs.qmlmodels
import Caelestia.Config
import Caelestia.Scheme
import qs.pieces
import qs.modules.nexus

Repeater {
    id: root

    required property var table
    property PageBase page: null
    property NexusState nState: root.page?.nState ?? null
    property bool everywhere
    property var values: null
    property var keep: null
    property bool disabled

    readonly property var kindByField: ({
        each: "each", page: "way", open: "way", sure: "question", run: "button", spread: "chips", long: "pick", choices: "choice",
        to: "number", high: "slider", hint: "field", value: "words", actions: "words", note: "note"
    })
    readonly property var entries: root.table.map((row, at) => root.entry(row, String(at)))

    function entry(row: var, id: string): var {
        return Object.assign({ kind: root.kindOf(row) }, row, { id });
    }

    function entriesOf(list: var): var {
        return Array.from(list.each() ?? []).map((thing, at) => {
            const row = list.row(thing, at);
            return root.entry(row, `${list.id}:${row.id ?? (typeof row.text === "string" ? row.text : at)}`);
        });
    }

    function kindOf(row: var): string {
        const field = Object.keys(root.kindByField).find(name => name in row);
        return field ? root.kindByField[field] : "switch";
    }

    function now(field: var, missing: var): var {
        return (typeof field === "function" ? field() : field) ?? missing;
    }

    function inside(tree: var, path: var): var {
        return path.reduce((node, name) => node[name], tree);
    }

    function read(row: var): var {
        if (row.get)
            return row.get();
        return root.values ? root.values[row.key] : root.inside(root.everywhere ? GlobalConfig : root.Config, row.key.split("."));
    }

    function write(row: var, value: var): void {
        if (row.set)
            return row.set(value);
        if (root.keep)
            return root.keep(row.key, value);
        const path = row.key.split(".");
        const name = path.pop();
        root.inside(GlobalConfig, path)[name] = value;
    }

    function isShown(row: var): bool {
        return Boolean(root.now(row.shown, true));
    }

    function isOff(row: var): bool {
        return root.disabled || Boolean(root.now(row.off, false));
    }

    function rounded(value: real, step: real): real {
        return Math.round(Math.round(value / step) * step * 1000) / 1000;
    }

    model: KeyedRows {
        objectProp: "id"
        rows: [].concat(...root.entries.map(row => row.each ? root.entriesOf(row) : row))
    }

    DelegateChooser {
        role: "kind"

        DelegateChoice {
            roleValue: "switch"

            ToggleRow {
                required property var modelData

                visible: root.isShown(modelData)
                disabled: root.isOff(modelData)
                icon.name: root.now(modelData.icon, "")
                text: root.now(modelData.text, "")
                subtext: root.now(modelData.about, "")
                picture: root.now(modelData.picture, "")
                ticks: Boolean(modelData.ticks)
                checked: Boolean(root.read(modelData))
                onToggled: root.write(modelData, checked)
            }
        }

        DelegateChoice {
            roleValue: "number"

            StepperRow {
                required property var modelData
                readonly property real shows: modelData.shows ?? 1

                visible: root.isShown(modelData)
                icon: root.now(modelData.icon, "")
                label: root.now(modelData.text, "")
                subtext: root.now(modelData.about, "")
                from: root.now(modelData.from, 0)
                to: root.now(modelData.to, 0)
                stepSize: modelData.step ?? 1
                enabled: !root.isOff(modelData)
                value: root.rounded(root.read(modelData) * shows, 0.001)
                onMoved: v => root.write(modelData, root.rounded(v / shows, 0.001))
            }
        }

        DelegateChoice {
            roleValue: "slider"

            SliderRow {
                required property var modelData
                readonly property real now: root.read(modelData) ?? modelData.low
                readonly property real room: modelData.high - modelData.low

                visible: root.isShown(modelData)
                icon: root.now(modelData.icon, "")
                label: root.now(modelData.text, "")
                enabled: !root.isOff(modelData)
                to: root.now(modelData.beyond, 1)
                value: (now - modelData.low) / room
                valueLabel: modelData.words ? modelData.words(now) : `${Math.round(value * 100)}%`
                onMoved: part => root.write(modelData, root.rounded(modelData.low + part * room, modelData.step ?? 0.001))
            }
        }

        DelegateChoice {
            roleValue: "choice"

            ChoiceRow {
                required property var modelData

                visible: root.isShown(modelData)
                icon: root.now(modelData.icon, "")
                label: root.now(modelData.text, "")
                subtext: root.now(modelData.about, "")
                enabled: !root.isOff(modelData)
                menuOnTop: Boolean(modelData.above)
                fallbackText: root.now(modelData.otherwise, "")
                choices: root.now(modelData.choices, [])
                value: root.read(modelData)
                onPicked: value => root.write(modelData, value)
            }
        }

        DelegateChoice {
            roleValue: "chips"

            ChipRow {
                required property var modelData

                visible: root.isShown(modelData)
                label: root.now(modelData.text, "")
                subtext: root.now(modelData.about, "")
                enabled: !root.isOff(modelData)
                fallbackText: root.now(modelData.otherwise, "")
                choices: root.now(modelData.choices, [])
                value: root.read(modelData)
                onPicked: value => root.write(modelData, value)
            }
        }

        DelegateChoice {
            roleValue: "pick"

            PickRow {
                required property var modelData

                page: root.page
                visible: root.isShown(modelData)
                icon: root.now(modelData.icon, "list")
                label: root.now(modelData.text, "")
                subtext: root.now(modelData.about, "")
                enabled: !root.isOff(modelData)
                fallbackText: root.now(modelData.otherwise, "")
                choices: root.isShown(modelData) ? root.now(modelData.choices, []) : []
                value: root.read(modelData)
                onPicked: value => root.write(modelData, value)
            }
        }

        DelegateChoice {
            roleValue: "field"

            TextFieldRow {
                id: typed

                required property var modelData
                property string refused

                visible: root.isShown(modelData)
                icon: root.now(modelData.icon, "")
                label: root.now(modelData.text, "")
                subtext: root.now(modelData.about, "")
                enabled: !root.isOff(modelData)
                placeholderText: root.now(modelData.hint, "")
                maximumLength: root.now(modelData.most, 32767)
                smallField: Boolean(modelData.small)
                errorText: root.now(modelData.wrong, "")
                validate: words => words === "" || words !== typed.refused
                value: modelData.get || modelData.key ? root.read(modelData) ?? "" : ""
                onVisibleChanged: {
                    if (visible && modelData.asks)
                        typed.takeKeys();
                }
                onValueEdited: words => {
                    if (modelData.typing)
                        modelData.typing(words);
                }
                onEditingFinished: words => {
                    if (modelData.set || modelData.key)
                        root.write(modelData, words);
                }
                onAccepted: words => {
                    if (!modelData.take)
                        return;
                    typed.refused = modelData.take(words) === false ? words : "";
                    if (typed.refused === "" && !modelData.get && !modelData.key)
                        typed.clear();
                }
            }
        }

        DelegateChoice {
            roleValue: "words"

            InfoRow {
                required property var modelData

                visible: root.isShown(modelData)
                icon: root.now(modelData.icon, "")
                picture: root.now(modelData.picture, "")
                label: root.now(modelData.text, "")
                subtext: root.now(modelData.about, "")
                value: root.now(modelData.value, "")
                level: root.now(modelData.level, -1)
                actions: root.now(modelData.actions, [])
            }
        }

        DelegateChoice {
            roleValue: "way"

            NavRow {
                required property var modelData

                visible: root.isShown(modelData)
                disabled: root.isOff(modelData)
                icon: root.now(modelData.icon, "")
                text: root.now(modelData.text, "")
                subtext: root.now(modelData.about, "")
                onClicked: modelData.page ? root.nState.openSubPage(modelData.page) : modelData.open()
            }
        }

        DelegateChoice {
            roleValue: "button"

            RowButton {
                required property var modelData

                visible: root.isShown(modelData)
                disabled: root.isOff(modelData)
                icon: root.now(modelData.icon, "")
                text: root.now(modelData.text, "")
                subtext: root.now(modelData.about, "")
                trailingIcon: root.now(modelData.end, "")
                plainEnd: Boolean(modelData.plain)
                onClicked: modelData.run()
            }
        }

        DelegateChoice {
            roleValue: "question"

            ConfirmRow {
                required property var modelData

                visible: root.isShown(modelData)
                disabled: root.isOff(modelData)
                icon: root.now(modelData.icon, "delete")
                iconLabel.color: modelData.calm ? Colours.palette.onSurfaceVariant : Colours.palette.error
                action: root.now(modelData.text, "")
                question: root.now(modelData.sure, "")
                subtext: root.now(modelData.about, "")
                about: root.now(modelData.of, null)
                onConfirmed: modelData.run()
            }
        }

        DelegateChoice {
            roleValue: "note"

            NoteText {
                required property var modelData

                visible: text !== "" && root.isShown(modelData)
                text: root.now(modelData.note, "")
                bad: Boolean(root.now(modelData.bad, false))
            }
        }
    }
}
