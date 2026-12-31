#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

if [[ -x /usr/lib/qt6/bin/qmllint ]]; then
    QMLLINT=/usr/lib/qt6/bin/qmllint
elif command -v qmllint-qt6 >/dev/null 2>&1; then
    QMLLINT="$(command -v qmllint-qt6)"
elif command -v qmllint >/dev/null 2>&1; then
    QMLLINT="$(command -v qmllint)"
else
    echo "ERROR: qmllint not found" >&2
    exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
    echo "ERROR: python3 not found" >&2
    exit 1
fi

FAILED=0

echo "[1/3] Running qmllint..."
mapfile -t QML_FILES < <(
    find "$SCRIPT_DIR" -name '*.qml' \
        ! -path '*/slots/*/broken/*' \
        | sort
)
if [[ ${#QML_FILES[@]} -eq 0 ]]; then
    echo "FAIL: no QML files found under $SCRIPT_DIR" >&2
    FAILED=1
else
    LINT_RC=0
    LINT_OUT="$("$QMLLINT" "${QML_FILES[@]}" 2>&1)" || LINT_RC=$?
    if [[ "$LINT_RC" -ne 0 || -n "$LINT_OUT" ]]; then
        [[ -n "$LINT_OUT" ]] && echo "$LINT_OUT" >&2
        echo "FAIL: qmllint reported warnings or errors (exit $LINT_RC)" >&2
        FAILED=1
    fi
fi

echo "[2/3] Checking part import/path isolation and [3/3] validating profiles + slot metadata..."
if ! python3 - "$SCRIPT_DIR" <<'PY'
import json
import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1])
errors = []

NAME_RE = re.compile(r"^[a-zA-Z0-9_-]+$")
ALLOWED_MODULES = {
    "QtQuick",
    "Quickshell",
    "Quickshell.Wayland",
    "qs.pieces",
    "qs.pieces.desktop",
}
ALLOWED_PROFILE_KEYS = {"name", "extends", "mode", "tokens", "look", "slots"}
ALLOWED_SLOT_KEYS = {"impl", "tokens"}
ALLOWED_META_KEYS = {"scope", "mustMap", "engineHosted"}

# Strip // and /* */ comments while preserving string literals and line numbers.
TOKEN_RE = re.compile(
    r'("(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'|`(?:\\.|[^`\\])*`|//[^\n]*|/\*[\s\S]*?\*/)'
)
STRING_RE = re.compile(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'|`(?:\\.|[^`\\])*`')
IMPORT_STMT_RE = re.compile(r"^\.?import\s+(.+?)$")


def strip_comments_preserve_lines(text: str) -> str:
    def repl(match: re.Match) -> str:
        tok = match.group(0)
        if tok.startswith("//"):
            return ""
        if tok.startswith("/*"):
            return "\n" * tok.count("\n")
        return tok

    return TOKEN_RE.sub(repl, text)


def parse_engine_hosts(shell_qml: pathlib.Path) -> set[str]:
    if not shell_qml.is_file():
        return set()
    cleaned = strip_comments_preserve_lines(shell_qml.read_text(encoding="utf-8"))
    m = re.search(r"engineHosts\s*:\s*\(\s*\{([\s\S]*?)\}\s*\)", cleaned)
    if not m:
        return set()
    return set(re.findall(r"(?:^|[,{\s])([a-zA-Z0-9_-]+)\s*:", m.group(1)))


def stays_inside_dir(base_dir: pathlib.Path, rel_text: str, boundary: pathlib.Path) -> bool:
    if not rel_text or "\\" in rel_text or "\0" in rel_text:
        return False
    if rel_text.startswith("/") or re.match(r"^[a-zA-Z][a-zA-Z0-9+.-]*:", rel_text):
        return False
    if "${" in rel_text:
        before_last_dotdot = rel_text.rsplit("..", 1)[0] if ".." in rel_text else ""
        if "${" in before_last_dotdot:
            return False
        rel_text = re.sub(r"\$\{[^}]*\}", "x", rel_text)
    try:
        resolved = (base_dir / rel_text).resolve()
        bound = boundary.resolve()
        return resolved == bound or bound in resolved.parents
    except OSError:
        return False


def check_source_file(
    path: pathlib.Path,
    context: str,
    allowed_style_imports: set[str],
    same_style_root: pathlib.Path | None = None,
) -> None:
    cleaned = strip_comments_preserve_lines(path.read_text(encoding="utf-8"))
    for lineno, raw_line in enumerate(cleaned.splitlines(), 1):
        for stmt in raw_line.split(";"):
            s = stmt.strip()
            if not s:
                continue
            m = IMPORT_STMT_RE.match(s)
            if m:
                target = m.group(1).split(" as ")[0].strip()
                # Strip trailing version specifier (e.g. "QtQuick 2.15") if unquoted
                if not target.startswith(('"', "'")):
                    target_mod = target.split()[0]
                    if target_mod in ALLOWED_MODULES or target_mod.startswith("QtQuick."):
                        continue
                    errors.append(f"{path}:{lineno}: forbidden import {target!r} in {context}")
                    continue
                if target in allowed_style_imports:
                    continue
                if same_style_root is not None and len(target) >= 2 and target[0] == target[-1]:
                    if stays_inside_dir(path.parent, target[1:-1], same_style_root):
                        continue
                errors.append(f"{path}:{lineno}: forbidden import {target!r} in {context}")
                continue

            # Outside an allowed style import, forbid any string literal containing "../"
            # (blocks Loader { source: "../../bar/default/Surface.qml" }, Qt.createComponent, etc.),
            # except relative paths inside styles/<same style>/ that resolve inside that same style folder.
            for str_m in STRING_RE.finditer(s):
                lit = str_m.group(0)
                inner = lit[1:-1]
                if "../" in inner or "..\\" in inner:
                    if same_style_root is not None and stays_inside_dir(path.parent, inner, same_style_root):
                        continue
                    errors.append(f"{path}:{lineno}: forbidden parent path {lit} in {context}")


engine_hosts = parse_engine_hosts(root / "shell.qml")

def check_qmldir(folder: pathlib.Path, qml_files: list[pathlib.Path], reason: str) -> None:
    qmldir_file = folder / "qmldir"
    if not qmldir_file.is_file():
        errors.append(f"{qmldir_file.relative_to(root)}: missing qmldir ({reason})")
        return
    listed_files = set()
    for lineno, raw_line in enumerate(qmldir_file.read_text(encoding="utf-8").splitlines(), 1):
        line = raw_line.split("#", 1)[0].strip()
        if not line:
            continue
        parts = line.split()
        if parts[0] == "singleton" and len(parts) == 4:
            listed_files.add(parts[3])
        elif len(parts) == 3:
            listed_files.add(parts[2])
        elif parts[0] in ("module", "prefer", "classname", "plugin", "typeinfo", "depends", "import"):
            continue
        else:
            errors.append(f"{qmldir_file.relative_to(root)}:{lineno}: unrecognized qmldir entry {raw_line!r}")
    for qf in qml_files:
        if qf.name not in listed_files:
            errors.append(
                f"{qmldir_file.relative_to(root)}: missing entry for {qf.name} (add '{qf.stem} 1.0 {qf.name}')"
            )
    for fname in sorted(listed_files):
        if not (folder / fname).is_file():
            errors.append(f"{qmldir_file.relative_to(root)}: lists missing file {fname}")


# 1. Check all .qml, .js, .mjs files under slots/ (excluding broken) and styles/.
for slot_dir in sorted((root / "slots").iterdir()):
    if not slot_dir.is_dir():
        continue
    for impl_dir in sorted(slot_dir.iterdir()):
        if not impl_dir.is_dir() or impl_dir.name == "broken":
            continue
        qml_in_part = sorted(p for p in impl_dir.glob("*.qml") if p.is_file())
        if len(qml_in_part) > 1:
            check_qmldir(impl_dir, qml_in_part, "required by Quickshell for multi-file part folders")

for src in sorted((root / "slots").rglob("*")):
    if not src.is_file() or src.suffix not in (".qml", ".js", ".mjs"):
        continue
    rel = src.relative_to(root / "slots")
    parts = rel.parts
    if len(parts) < 3:
        errors.append(f"{src}: expected slots/<slot>/<impl>/<file>")
        continue
    slot, impl = parts[0], parts[1]
    if impl == "broken":
        continue
    allowed_styles = (
        {f'"../../../styles/{impl}"', f'"../../../styles/{impl}/{slot}"'}
        if src.suffix == ".qml"
        else set()
    )
    check_source_file(src, f"{slot}/{impl}", allowed_styles)

if (root / "styles").exists():
    for style_dir in sorted((root / "styles").iterdir()):
        if not style_dir.is_dir():
            continue
        qml_in_style = sorted(p for p in style_dir.glob("*.qml") if p.is_file())
        if qml_in_style:
            check_qmldir(style_dir, qml_in_style, "required by Quickshell qs:@/qs/... relative imports")
        for sub_dir in sorted(p for p in style_dir.iterdir() if p.is_dir()):
            qml_in_sub = sorted(p for p in sub_dir.glob("*.qml") if p.is_file())
            if qml_in_sub:
                check_qmldir(sub_dir, qml_in_sub, "required by Quickshell qs:@/qs/... relative imports")
        for src in sorted(style_dir.rglob("*")):
            if not src.is_file() or src.suffix not in (".qml", ".js", ".mjs"):
                continue
            check_source_file(src, f"style {src.relative_to(root / 'styles')}", set(), same_style_root=style_dir)

# 2. Validate slot.json metadata files and consistency with shell.qml engineHosts.
meta_hosted_slots = set()
for meta_file in sorted((root / "slots").glob("*/slot.json")):
    slot_name = meta_file.parent.name
    try:
        data = json.loads(meta_file.read_text(encoding="utf-8"))
    except Exception as exc:
        errors.append(f"{meta_file}: invalid JSON: {exc}")
        continue
    if not isinstance(data, dict):
        errors.append(f"{meta_file}: root must be a JSON object")
        continue
    for k in data:
        if k not in ALLOWED_META_KEYS:
            errors.append(f"{meta_file}: unknown key {k!r}")
    if "scope" in data and data["scope"] not in ("perMonitor", "global"):
        errors.append(f"{meta_file}: invalid scope {data['scope']!r}")
    if "mustMap" in data and not isinstance(data["mustMap"], bool):
        errors.append(f"{meta_file}: mustMap must be bool")
    if "engineHosted" in data:
        if not isinstance(data["engineHosted"], bool):
            errors.append(f"{meta_file}: engineHosted must be bool")
        elif data["engineHosted"]:
            meta_hosted_slots.add(slot_name)
            if slot_name not in engine_hosts:
                errors.append(f"{meta_file}: declares engineHosted: true but no host in shell.qml engineHosts")

for hosted_slot in sorted(engine_hosts):
    if hosted_slot not in meta_hosted_slots:
        errors.append(
            f"slots/{hosted_slot}/slot.json: hosted in shell.qml engineHosts but missing slot.json with engineHosted: true"
        )

# 3. Validate all profiles: JSON schema, unknown keys, inheritance, cycles, impl existence.
profiles_dir = root / "profiles"
raw_profiles = {}
for pfile in sorted(profiles_dir.glob("*.json")):
    pname = pfile.stem
    try:
        data = json.loads(pfile.read_text(encoding="utf-8"))
    except Exception as exc:
        errors.append(f"{pfile}: invalid JSON: {exc}")
        continue
    if not isinstance(data, dict):
        errors.append(f"{pfile}: root must be a JSON object")
        continue
    for k in data:
        if k not in ALLOWED_PROFILE_KEYS:
            errors.append(f"{pfile}: unknown top-level key {k!r}")
    if "name" in data and (not isinstance(data["name"], str) or not data["name"]):
        errors.append(f"{pfile}: name must be a non-empty string")
    if "extends" in data and (not isinstance(data["extends"], str) or not NAME_RE.match(data["extends"])):
        errors.append(f"{pfile}: invalid extends {data['extends']!r}")
    if "mode" in data and data["mode"] not in ("dark", "light"):
        errors.append(f"{pfile}: invalid mode {data['mode']!r}")
    if "tokens" in data and not isinstance(data["tokens"], dict):
        errors.append(f"{pfile}: tokens must be a JSON object")
    slots = data.get("slots", {})
    if not isinstance(slots, dict):
        errors.append(f"{pfile}: slots must be a JSON object")
        continue
    for sname, sentry in slots.items():
        if not NAME_RE.match(sname):
            errors.append(f"{pfile}: invalid slot name {sname!r}")
            continue
        if not isinstance(sentry, dict):
            errors.append(f"{pfile}: slot {sname!r} must be a JSON object")
            continue
        for k in sentry:
            if k not in ALLOWED_SLOT_KEYS:
                errors.append(f"{pfile}: unknown key {k!r} in slot {sname!r}")
        if "impl" in sentry and (not isinstance(sentry["impl"], str) or not NAME_RE.match(sentry["impl"])):
            errors.append(f"{pfile}: invalid impl {sentry['impl']!r} in slot {sname!r}")
        if "tokens" in sentry and not isinstance(sentry["tokens"], dict):
            errors.append(f"{pfile}: tokens in slot {sname!r} must be a JSON object")
    raw_profiles[pname] = data


def resolve(name, chain):
    if name in chain:
        raise ValueError("inheritance cycle: " + " -> ".join(chain + [name]))
    if name not in raw_profiles:
        raise ValueError(f"missing parent profile {name!r}")
    cur = raw_profiles[name]
    merged_slots = {}
    if "extends" in cur:
        merged_slots = resolve(cur["extends"], chain + [name])
    for sname, sentry in cur.get("slots", {}).items():
        prev = merged_slots.get(sname, {})
        impl = sentry.get("impl", prev.get("impl"))
        merged_slots[sname] = {"impl": impl}
    return merged_slots


for pname in sorted(raw_profiles):
    try:
        resolved_slots = resolve(pname, [])
        if pname != "default" and "default" in raw_profiles:
            def_slots = resolve("default", [])
            for sname, sentry in def_slots.items():
                resolved_slots.setdefault(sname, sentry)
    except ValueError as exc:
        errors.append(f"profiles/{pname}.json: {exc}")
        continue

    if not resolved_slots:
        errors.append(f"profiles/{pname}.json: resolves to zero slots")
        continue

    for sname, sentry in resolved_slots.items():
        impl = sentry.get("impl")
        if not impl:
            errors.append(f"profiles/{pname}.json: slot {sname!r} has no impl after inheritance")
            continue
        surf = root / "slots" / sname / impl / "Surface.qml"
        if not surf.is_file():
            errors.append(f"profiles/{pname}.json: missing {surf.relative_to(root)}")

if errors:
    for err in errors:
        print(f"FAIL: {err}", file=sys.stderr)
    sys.exit(1)

valid_qml_count = sum(1 for p in root.rglob("*.qml") if "broken" not in p.parts)
print(f"PASS: checked {valid_qml_count} QML files (excluding broken), imports/paths, slot metadata, and {len(raw_profiles)} profiles.")
PY
then
    FAILED=1
fi

if [[ "$FAILED" -ne 0 ]]; then
    exit 1
fi
