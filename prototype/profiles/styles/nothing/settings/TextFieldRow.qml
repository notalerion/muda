// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import qs.pieces

FieldPill {
    id: root

    readonly property string currentText: root.input.text
    readonly property bool secret: Boolean(root.control?.secret)
    readonly property string errText: String(root.control?.errorText ?? "")

    function clear(): void {
        Secret.wipe(root.input);
    }

    title: String(root.control?.label ?? "")
    hint: String(root.control?.placeholderText ?? "")
    fieldWidth: root.control?.smallField ? 160 : 320
    wrong: {
        const allowed = root.control?.validate;
        return typeof allowed === "function" && !allowed(root.input.text);
    }
    note: [root.input.activeFocus ? String(root.control?.keysNote ?? "") : "", root.wrong && root.errText !== "" ? root.errText : String(root.control?.subtext ?? "")].filter(Boolean).join(" · ")
    noteBad: root.wrong && root.errText !== ""
    usable: root.control?.enabled ?? true

    input.text: String(root.control?.value ?? "")
    input.echoMode: root.secret ? TextInput.Password : TextInput.Normal
    input.inputMethodHints: root.secret ? Qt.ImhSensitiveData | Qt.ImhNoPredictiveText : Qt.ImhNone
    input.maximumLength: Number(root.control?.maximumLength ?? 32767)
    input.validator: root.control?.validator ?? null
    input.onTextEdited: {
        if (typeof root.control?.valueEdited === "function")
            root.control.valueEdited(root.input.text);
    }
    input.onAccepted: {
        if (typeof root.control?.accepted === "function")
            root.control.accepted(root.input.text);
    }
    input.onEditingFinished: {
        if (typeof root.control?.editingFinished === "function")
            root.control.editingFinished(root.input.text);
    }
}
