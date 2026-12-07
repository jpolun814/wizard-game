# /// script
# requires-python = ">=3.10"
# dependencies = ["soundfile", "numpy"]
# ///
"""CLAUDE.md, audio: every sound the game names has a real file, and every file decodes, is not empty, not silent and not clipped.

Checks:
- every sound name in data/sounds.json and in every spell's `sounds` (data/spells/*.tres) has its file under audio/ (.ogg or .wav);
- every .ogg and .wav under audio/ decodes, has samples, is not silent (peak under 0.001), and does not clip (the full-scale sample repeated more than
  2 times in a row);
- every key in data/sound_levels.json is a sound that exists.

Run alone:  uv run --isolated --with soundfile --with numpy python -I tests/static/sounds_audit.py   (exit code 0 means all is well; each problem prints one line)
Needs soundfile and numpy: the runner runs it under uv, the way this header says. Never pip install.
"""

import json
import re
import sys
from pathlib import Path

import numpy as np
import soundfile as sf

ROOT = Path(__file__).resolve().parent.parent.parent
AUDIO = ROOT / "audio"
SILENT_BELOW = 0.001
CLIP_RUN = 2  # more than this many full-scale samples in a row is clipping
SPELL_SOUNDS = re.compile(r"^sounds = \{(.*)\}\s*$", re.MULTILINE)
PAIR = re.compile(r'"[^"]+"\s*:\s*"([^"]+)"')


def named_sounds() -> set:
    """Every sound name the game asks for: the shared table, and each spell's own sounds."""
    names = set()
    table = json.loads((ROOT / "data" / "sounds.json").read_text(encoding="utf-8"))
    for events in table.values():
        names.update(events.values())
    for path in (ROOT / "data" / "spells").glob("*.tres"):
        block = SPELL_SOUNDS.search(path.read_text(encoding="utf-8", errors="replace"))
        if block:
            names.update(PAIR.findall(block.group(1)))
    return names


def file_of(name: str) -> Path | None:
    """The first file of a sound: a sound is one file, or several variants named `<name>_1`, `<name>_2`... (Sfx picks among them)."""
    for extension in (".ogg", ".wav"):
        candidate = AUDIO / (name + extension)
        if candidate.exists():
            return candidate
    variants = sorted(p for p in AUDIO.glob(name + "_*") if p.suffix in (".ogg", ".wav") and p.stem[len(name) + 1:].isdigit())
    return variants[0] if variants else None


def longest_run_at_full_scale(samples: np.ndarray) -> int:
    """The longest run of samples sitting at full scale (plus or minus 1.0), which is what clipping looks like."""
    at_full = np.abs(samples.reshape(-1)) >= 0.9999  # (all channels in one line: a clip on any channel counts)
    if not at_full.any():
        return 0
    edges = np.diff(np.concatenate(([0], at_full.astype(np.int8), [0])))
    starts = np.where(edges == 1)[0]
    ends = np.where(edges == -1)[0]
    return int((ends - starts).max())


def main() -> int:
    problems = []
    names = named_sounds()
    for name in sorted(names):
        if file_of(name) is None:
            problems.append("sound '%s' is named by the game but has no file audio/%s.ogg or .wav" % (name, name))
    for path in sorted(AUDIO.rglob("*")):
        if path.suffix not in (".ogg", ".wav"):
            continue
        relative = path.relative_to(ROOT).as_posix()
        try:
            data, _rate = sf.read(str(path), always_2d=True)
        except Exception as error:  # a file that does not decode is the finding, whatever the reader says
            problems.append("%s does not decode: %s" % (relative, error))
            continue
        if data.size == 0:
            problems.append("%s is empty" % relative)
            continue
        peak = float(np.max(np.abs(data)))
        if peak < SILENT_BELOW:
            problems.append("%s is silent (peak %.5f)" % (relative, peak))
        run = longest_run_at_full_scale(data)
        if run > CLIP_RUN:
            problems.append("%s clips (%d full-scale samples in a row)" % (relative, run))
    levels = json.loads((ROOT / "data" / "sound_levels.json").read_text(encoding="utf-8"))
    for key in sorted(levels):
        if key not in names and file_of(key) is None:
            problems.append("data/sound_levels.json has a level for '%s', which is not a sound" % key)
    for line in problems:
        print(line)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
