"""Fast stdlib-only static invariant checks for wizard-game."""

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

ASSET_EXTS = (
    ".gd", ".tscn", ".tres", ".res", ".png", ".ogg", ".wav", ".fnt", ".gdshader", ".json"
)
RES_RE = re.compile(r"res://[A-Za-z0-9_./\-]+")
STRING_RE = re.compile(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'')
GLOBAL_RNG_RE = re.compile(
    r"(?<!\.)\b(randf|randi|randf_range|randi_range|pick_random)\s*\(|\.\bshuffle\s*\("
)
SCHOOL_NAMES = ("Fire", "Water", "Air", "Earth", "Flora", "Shadow", "Blood")
SCHOOL_BRANCH_RE = re.compile(
    r'\bschool\s*(?:==|!=|in)\s*(?:\[\s*)?["\'](?:' + "|".join(SCHOOL_NAMES) + r')["\']'
)
SPELL_IS_RE = re.compile(r"\bis\s+([A-Z][A-Za-z0-9_]*)\b")
ALLOWED_LAW_TYPES = frozenset({
    "Node", "Node2D", "CharacterBody2D", "RigidBody2D", "StaticBody2D", "Area2D",
    "Wizard", "Mob", "Boulder", "Decoy", "BarrierBubble", "Piranhas",
    "Array", "Dictionary", "String", "StringName", "Vector2", "Variant", "Object",
    "Spell", "Element", "Projectile", "Cloud",
})
REMOVED_ENV_VARS = (
    "WIZARD_SEED", "WIZARD_HUB", "WIZARD_COPY", "WIZARD_TRACE",
    "WIZARD_LAG_MS", "WIZARD_LOSS", "WIZARD_CHECK",
)


def _strip_gd_comment(line: str) -> str:
    """Removes trailing # comment outside string literals."""
    in_quote = ""
    escaped = False
    for idx, ch in enumerate(line):
        if escaped:
            escaped = False
            continue
        if ch == "\\" and in_quote:
            escaped = True
            continue
        if in_quote:
            if ch == in_quote:
                in_quote = ""
            continue
        if ch in ('"', "'"):
            in_quote = ch
        elif ch == "#":
            return line[:idx]
    return line


def _strip_strings(code: str) -> str:
    return STRING_RE.sub('""', code)


def check_res_paths(root: Path = ROOT) -> list[str]:
    """Every literal res:// path with a known asset/script extension exists on disk."""
    errors: list[str] = []
    for top in ("scripts", "scenes", "data", "ui"):
        top_dir = root / top
        if not top_dir.exists():
            continue
        for path in sorted(top_dir.rglob("*")):
            if not path.is_file() or path.suffix not in (".gd", ".tscn", ".tres", ".json"):
                continue
            rel_file = path.relative_to(root).as_posix()
            text = path.read_text(encoding="utf-8", errors="ignore")
            for lineno, line in enumerate(text.splitlines(), 1):
                code = _strip_gd_comment(line) if path.suffix == ".gd" else line
                for match in RES_RE.findall(code):
                    rel = match[6:]
                    if not rel or "*" in rel or rel.endswith("/"):
                        continue
                    if not rel.endswith(ASSET_EXTS):
                        continue
                    if not (root / rel).exists():
                        errors.append(f"{rel_file}:{lineno}: missing {match}")
    return errors


def check_dice_rule(root: Path = ROOT) -> list[str]:
    """Nothing in scripts/ calls global RNG functions or Array.shuffle() (use Dice)."""
    errors: list[str] = []
    scripts_dir = root / "scripts"
    for path in sorted(scripts_dir.rglob("*.gd")):
        rel_file = path.relative_to(root).as_posix()
        text = path.read_text(encoding="utf-8", errors="ignore")
        for lineno, line in enumerate(text.splitlines(), 1):
            code = _strip_strings(_strip_gd_comment(line))
            if GLOBAL_RNG_RE.search(code):
                errors.append(f"{rel_file}:{lineno}: raw RNG call: {code.strip()}")
    return errors


def check_world_laws(root: Path = ROOT) -> list[str]:
    """Elements, Substances, and Damage never branch on spell classes or school names."""
    errors: list[str] = []
    law_files = (
        "scripts/spells/elements.gd",
        "scripts/spells/substances.gd",
        "scripts/spells/damage.gd",
    )
    spell_classes: set[str] = set()
    for sp in (root / "scripts" / "spells").glob("*.gd"):
        if sp.name in ("elements.gd", "substances.gd", "damage.gd"):
            continue
        first_lines = sp.read_text(encoding="utf-8", errors="ignore").splitlines()[:5]
        for ln in first_lines:
            m = re.match(r"^class_name\s+([A-Za-z0-9_]+)", ln)
            if m:
                spell_classes.add(m.group(1))
    # Never forbid body/generic types even if defined under scripts/spells.
    spell_classes -= ALLOWED_LAW_TYPES
    for rel_file in law_files:
        path = root / rel_file
        if not path.exists():
            errors.append(f"{rel_file}: missing world-law script")
            continue
        text = path.read_text(encoding="utf-8", errors="ignore")
        for lineno, line in enumerate(text.splitlines(), 1):
            code = _strip_gd_comment(line)
            if SCHOOL_BRANCH_RE.search(code):
                errors.append(f"{rel_file}:{lineno}: school branch in world law: {code.strip()}")
            for m in SPELL_IS_RE.finditer(code):
                cls = m.group(1)
                if cls in spell_classes:
                    errors.append(
                        f"{rel_file}:{lineno}: spell-class check `is {cls}` in world law"
                    )
    return errors


def _audio_keys(root: Path) -> set[str]:
    """Indexes audio/ filenames identically to scripts/core/sfx.gd."""
    keys: set[str] = set()
    audio_dir = root / "audio"
    if not audio_dir.exists():
        return keys
    for path in audio_dir.iterdir():
        if not path.is_file() or path.suffix not in (".ogg", ".wav"):
            continue
        base = path.stem
        key = base
        if "_" in base:
            prefix, tail = base.rsplit("_", 1)
            if tail.isdigit() and prefix:
                key = prefix
        keys.add(key)
    return keys


def check_sound_registry(root: Path = ROOT) -> list[str]:
    """Every sound referenced in data/sounds.json and data/spells/*.tres exists in audio/."""
    errors: list[str] = []
    keys = _audio_keys(root)
    sounds_json = root / "data" / "sounds.json"
    if not sounds_json.exists():
        return ["data/sounds.json: missing file"]
    data = json.loads(sounds_json.read_text(encoding="utf-8"))
    for owner, events in sorted(data.items()):
        if not isinstance(events, dict):
            continue
        for event, sound_name in sorted(events.items()):
            if sound_name and sound_name not in keys:
                errors.append(f"data/sounds.json: {owner}.{event} -> missing audio '{sound_name}'")
    for tres in sorted((root / "data" / "spells").glob("*.tres")):
        rel_file = tres.relative_to(root).as_posix()
        text = tres.read_text(encoding="utf-8", errors="ignore")
        m = re.search(r"^sounds\s*=\s*(\{.*\})\s*$", text, re.M)
        if not m:
            continue
        try:
            events = json.loads(m.group(1))
        except json.JSONDecodeError as exc:
            errors.append(f"{rel_file}: invalid sounds JSON ({exc})")
            continue
        for event, sound_name in sorted(events.items()):
            if sound_name and sound_name not in keys:
                errors.append(f"{rel_file}: {event} -> missing audio '{sound_name}'")
    return errors


def check_no_test_backdoors(root: Path = ROOT) -> list[str]:
    """None of the removed test-only environment variables remain in scripts/."""
    errors: list[str] = []
    env_re = re.compile(r"\b(" + "|".join(REMOVED_ENV_VARS) + r")\b")
    for path in sorted((root / "scripts").rglob("*.gd")):
        rel_file = path.relative_to(root).as_posix()
        text = path.read_text(encoding="utf-8", errors="ignore")
        for lineno, line in enumerate(text.splitlines(), 1):
            code = _strip_gd_comment(line)
            m = env_re.search(code)
            if m:
                errors.append(f"{rel_file}:{lineno}: removed test env var {m.group(1)}")
    return errors


def check_brain_no_spell_names(root: Path = ROOT) -> list[str]:
    """Nothing in scripts/brain/ may name a spell as a quoted string literal."""
    errors: list[str] = []
    spells_dir = root / "data" / "spells"
    brain_dir = root / "scripts" / "brain"
    if not spells_dir.exists() or not brain_dir.exists():
        return errors
    names: set[str] = set()
    name_re = re.compile(r'spell_name\s*=\s*"([^"]+)"')
    for path in sorted(spells_dir.glob("*.tres")):
        m = name_re.search(path.read_text(encoding="utf-8", errors="ignore"))
        if m:
            names.add(m.group(1))
    if not names:
        return errors
    for path in sorted(brain_dir.glob("*.gd")):
        rel_file = path.relative_to(root).as_posix()
        for lineno, line in enumerate(path.read_text(encoding="utf-8", errors="ignore").splitlines(), 1):
            code = _strip_gd_comment(line)
            for name in sorted(names):
                if f'"{name}"' in code or f"'{name}'" in code:
                    errors.append(f'{rel_file}:{lineno}: quoted spell name "{name}"')
    return errors


def check_no_gdlint_disable(root: Path = ROOT) -> list[str]:
    """No script may suppress gdlint rules with # gdlint:disable (standing order 8)."""
    errors: list[str] = []
    scripts_dir = root / "scripts"
    if not scripts_dir.exists():
        return errors
    for path in sorted(scripts_dir.rglob("*.gd")):
        rel_file = path.relative_to(root).as_posix()
        for lineno, line in enumerate(path.read_text(encoding="utf-8", errors="ignore").splitlines(), 1):
            if "gdlint:disable" in line:
                errors.append(f"{rel_file}:{lineno}: gdlint:disable comment forbidden")
    return errors


def check_test_hygiene(root: Path = ROOT) -> list[str]:
    """Keeps slow patterns out of the fast test layers (audit/unit) and blocks huge seed sweeps."""
    errors: list[str] = []
    tests_dir = root / "tests"
    if not tests_dir.exists():
        return errors
    big_wait_re = re.compile(r"\bwait_physics_frames\(\s*(\d+)\s*\)")
    big_loop_re = re.compile(r"^\s*for\s+\w+\s+in\s+(\d+)\s*:")
    world_build_re = re.compile(r"\b(?:SurfaceGen|WorldBuilder)\.build\(")
    for path in sorted(tests_dir.rglob("test_*.gd")):
        rel_file = path.relative_to(root).as_posix()
        lines = path.read_text(encoding="utf-8", errors="ignore").splitlines()
        in_audit = rel_file.startswith("tests/audit/")
        in_unit = rel_file.startswith("tests/unit/")
        for lineno, line in enumerate(lines, 1):
            code = _strip_gd_comment(line)
            if in_audit and ("TestStage.open(" in code or "wait_physics_frames(" in code):
                errors.append(
                    f"{rel_file}:{lineno}: audit tests must stay static (move live tests to tests/scene/)"
                )
            if in_unit:
                wm = big_wait_re.search(code)
                if wm and int(wm.group(1)) >= 300:
                    errors.append(
                        f"{rel_file}:{lineno}: unit test waits {wm.group(1)} physics frames (>= 300)"
                    )
            if world_build_re.search(code):
                indent = len(line) - len(line.lstrip())
                for back in range(lineno - 2, max(-1, lineno - 8), -1):
                    prev = _strip_gd_comment(lines[back])
                    lm = big_loop_re.match(prev)
                    if lm and (len(prev) - len(prev.lstrip())) < indent:
                        if int(lm.group(1)) >= 100:
                            errors.append(
                                f"{rel_file}:{lineno}: world/surface build inside {lm.group(1)}-iteration loop"
                            )
                        break
    return errors


def check_doc_paths(root: Path = ROOT) -> list[str]:
    """Every file path in backticks in AGENTS.md exists on disk."""
    errors: list[str] = []
    agents = root / "AGENTS.md"
    if not agents.exists():
        return errors
    text = agents.read_text(encoding="utf-8", errors="ignore")
    tick_re = re.compile(r"`([A-Za-z0-9_./\-]+\.(?:md|gd|py|tscn|tres|json))`")
    for lineno, line in enumerate(text.splitlines(), 1):
        for ref in tick_re.findall(line):
            if "*" in ref or ref.startswith("user://") or ref.startswith("http"):
                continue
            if "/" in ref:
                if not (root / ref).exists():
                    errors.append(f"AGENTS.md:{lineno}: missing {ref}")
            elif re.match(r"^\d\d[a-z]?_.*\.md$", ref):
                if not (root / "docs" / "handoff" / ref).exists():
                    errors.append(f"AGENTS.md:{lineno}: missing docs/handoff/{ref}")
    return errors


CHECKS = (
    ("res_paths", check_res_paths),
    ("dice_rule", check_dice_rule),
    ("world_laws", check_world_laws),
    ("sound_registry", check_sound_registry),
    ("no_test_backdoors", check_no_test_backdoors),
    ("brain_no_spell_names", check_brain_no_spell_names),
    ("no_gdlint_disable", check_no_gdlint_disable),
    ("test_hygiene", check_test_hygiene),
    ("doc_paths", check_doc_paths),
)


def run_all(root: Path = ROOT) -> tuple[int, list[tuple[str, list[str]]]]:
    results: list[tuple[str, list[str]]] = []
    failed = 0
    for name, fn in CHECKS:
        errs = fn(root)
        if errs:
            failed += 1
        results.append((name, errs))
    return failed, results


def main() -> int:
    failed, results = run_all()
    for name, errs in results:
        if errs:
            print(f"FAIL static/{name} ({len(errs)} issues)")
            for err in errs[:25]:
                print(f"  {err}")
            if len(errs) > 25:
                print(f"  ... and {len(errs) - 25} more")
        else:
            print(f"PASS static/{name}")
    return failed


if __name__ == "__main__":
    sys.exit(main())
