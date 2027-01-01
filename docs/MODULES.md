# Modules Contract (`modules/<name>/`)

A module is one self-contained folder that can be enabled, disabled, swapped for another module providing the same role, or deleted without touching anything else. No registry service, no dependency solver, and no versioning beyond `format`.

## 1. Folder Layout, Discovery & Single Implementation

| Location | Precedence | Rule |
|---|---|---|
| `~/.config/muda/modules/<name>/` (or `$MUDA_USER_DIR/modules/<name>/`) | `user` (wins) | Never overwritten by updates |
| `modules/<name>/` (shipped in release) | `shipped` | Fallback when no user module has `<name>` |

- **Single discovery/validation engine**: `shell/profiles/modules_engine.py` (Python, stdlib only) implements discovery, manifest validation, state management, hook execution, and `doctor` JSON/text output. Both the shell (`ModuleManager.qml`) and `muda doctor` call it so they never disagree, and `muda doctor` works without the shell running.
- Folder name must match `^[a-zA-Z0-9_-]+$` and equal `module.json` `name`.
- **Forward-compatible validation (LTS)**: unknown keys in `module.json` are **ignored** (reported as a notice by `muda doctor`), never `broken`. A module is `broken` only on invalid JSON, wrong type, missing required key, unsafe hook path (`..`/absolute), or `format > 1`.
- **Source binding**: enabled state in `modules.json` records `source` (`"user"` or `"shipped"`). If a user folder appears with the same name as an enabled shipped module, its hooks do **not** run automatically—it stays `off` (reason: source changed) until explicitly enabled; `undo` runs against the previously applied source.

## 2. Manifest (`module.json`)

```json
{
  "format": 1,
  "name": "pointer",
  "description": "Shake the cursor to find it",
  "provides": "pointer",
  "needs": ["hyprctl", "plugin:dynamic-cursors.so"],
  "userFiles": [],
  "settings": [
    {
      "key": "shakeThreshold",
      "type": "real",
      "default": 4.0,
      "label": "Shake sensitivity",
      "description": "Lower values trigger sooner",
      "min": 1.0,
      "max": 10.0,
      "step": 0.5,
      "unit": "",
      "profileOverride": false
    }
  ],
  "hooks": {
    "apply": "apply.sh",
    "undo": "undo.sh",
    "check": "check.sh"
  }
}
```

- Required: `format` (`1`), `name`, `description`, `provides` (role string; **at most one active module per role**), `hooks` (`{ apply?, undo?, check? }`, relative paths inside the module folder; the name of the hook is its one argument, so one file can be all three).
- Optional: `needs` (executables on `PATH`, `./relpath` inside module dir, or `plugin:<file>.so` resolved in `$MUDA_PLUGINS_DIR` / `build/plugins/`—missing means `off` with reason, never a crash), `userFiles` (array of `{ "path": "~/.zshrc", "reason": "Add source line for prompt" }` declaring external files that need consent before enabling), `settings` (typed array: required `key`, `type` in `"bool"|"int"|"real"|"choice"|"string"`, `default`, `label`; optional `description`, `min`, `max`, `step`, `unit`, `choices: [{ value, label }]`, `profileOverride: bool`).
- **Stale stored values**: if a stored setting no longer satisfies the manifest (type, range, or choices changed), fall back to `default` silently—never fail.

## 3. Isolation, Hook Execution, Lifecycle & File Safety

- Modules never import or call each other.
- What hooks in Python do alike is in `modules/hooks.py`, which belongs to no module: folders, JSON on stdin, whole files, links, the lock, one marked block in a file of the user, taking away only what was listed. `hooks.run(name, apply=, undo=, check=)` is the way in; an error is one line. INI files, with every other byte left as it is: `modules/ini.py`.
- **Execution**: hooks run **one at a time** (serialized queue + lock; a manifest with `"independent": true` says that its `apply` neither reads nor writes what belongs to another module, so at a start and a change of style it runs beside the others) in their own process group with a **10 s timeout** (on timeout the entire process group is killed before any undo runs). Hook stdout/stderr use temporary files rather than pipes so a hook that starts a background program and exits 0 completes immediately instead of timing out (daemons should still redirect stdio cleanly). Slider/rapid setting edits are debounced (`300 ms`) before `apply`. Every `apply` must be **idempotent** (safe to run twice).
- **Hook stdin JSON**: `{ "module", "provides", "profile", "styles", "fallback", "mode", "tokens", "settings", "moduleDir", "stateDir", "configDir", "pluginsDir", "consentGranted", "consentedPaths" }`: `styles` is the worn style and then the one it `extends`, one step only, and empty for `default`, which is no style; `fallback` is the second of them or empty. A file your style lacks: `hooks.first_with(hooks.styles_of(asked), has)` (no secrets; never write `RELEASE` paths into user files). Exit `0` succeeds; non-zero uses the first line of stderr/stdout as `reason`.
- **Path-bound consent & damaged state**: consent records the exact `userFiles` paths agreed to per source; adding a new path blocks `apply` (at enable, startup, reapply, or setting change) until re-consented. Damaged or higher-`format` `modules.json` is never overwritten silently—it is moved aside (`modules.json.damaged.<ts>`) with a warning. Disabling a module whose manifest is broken refuses and preserves its record.
- **Lifecycle**:
  - **Session start**: `muda-modules startup` reconciles enabled modules (skips any whose source changed or folder disappeared; runs `apply` for enabled modules). At login before the shell, Hyprland plugin loading (`plugins/dynamic-cursors/load.lua`) reads `~/.config/muda/modules.json` (or `active-modules`) to decide whether `dynamic-cursors.so` loads.
  - **Profile / mode switch**: ProfileHost writes `${XDG_CONFIG_HOME:-~/.config}/muda/active-profile` (the name in the first line, the style it extends in the second when there is one) and triggers `reapplyAll()` so enabled modules (including `terminal`/`shell-prompt`/`fetch`) receive the new profile/mode/tokens.
  - **Swap rollback**: enabling module B in a role occupied by A runs A's `undo` first; if A's `undo` fails, stop and report the error. Then run B's `apply`; if B's `apply` fails, run B's `undo`, re-apply A, and return B's failure reason.
  - **Safe user-file includes**: modules write owned files under `~/.config/muda/` and `$XDG_STATE_HOME/muda/`. Any include line added to an external user file (e.g. `~/.zshrc`) must require explicit consent + backup, point ONLY to a fixed path under `~/.config/muda/` (never a release dir), and guard with a file-exists test (`[ -r ~/.config/muda/... ] && source ...`) so deleting the module folder never breaks new shells.

## 4. Settings UI (`docs/SETTINGS.md`) & Engine API

- **Access boundary**: only Nexus (Settings app) and the `muda` CLI may enable/disable modules or change module settings—never a slot part.
- Nexus renders one generic `ModuleSettingsPage` using `docs/SETTINGS.md` shared rows: `bool` -> `ToggleRow`, `int`/`real` -> `SliderRow` (with `min`/`max`) or `StepperRow`, `choice` -> `SelectRow`, `string` -> `TextFieldRow`, preceded by an enable `ToggleRow` and status/missing-`needs` `InfoRow`.
- State persists in `~/.config/muda/modules.json` (`format: 1`, enabled map with `source`, per-role active name, user values, per-profile overrides).
- `ModuleManager` (Nexus + `muda` CLI):
  - `list()` -> `[{ name, description, provides, source, state ("on"|"off"|"broken"), reason, notices, enabled, missingNeeds, userFiles, settings, values, profileOverrides }]`
  - `setEnabled(name, enabled, consentGranted?)` -> if `enabled` and `userFiles` is non-empty and `!consentGranted`, returns `{ ok: false, needsConsent: true, userFiles }` so Nexus/CLI prompts first; otherwise performs swap/apply/undo with rollback.
  - `setSetting(name, key, value, profileName?)` -> validates/clamps, persists, debounces `apply` if `on`.
- Proof modules: `modules/pointer/module.json` (`provides: "pointer"`) and `modules/shared-input/module.json` (`provides: "shared-input"`).
