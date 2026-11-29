"""Converts the logs written before 2026-11-29 (space-separated lines) to the format of scripts/core/json_log.gd (JSON Lines packed with Zstandard).

    python -I tools/convert_old_logs.py            every old log in the game's user folder
    python -I tools/convert_old_logs.py FOLDER     the old logs in one folder

Each converted log is written beside its original, with the same name ending `.jsonl.zst` and the same time of last change. The originals are left as they
are. A log already converted is skipped. A line that cannot be read (cut short, or two written over each other) is kept whole, as {"type": "unparsed"}, so
nothing is lost. Once the old logs are gone this script has no more use.

Records of the old PlayRecorder (play_logs; removed from the game) keep its own meanings: person, mouse, controls, key, click, typed, book, world, start,
ground (how far down the ground lies, every 64 px sideways), nearby_wizard and nearby (placed from the person), new, hurt, fall, last_spell, end, and
`unknown` for two kinds (O and V) whose meaning is not recorded anywhere.
"""
import concurrent.futures
import gzip
import json
import os
import sys

import zstandard

LEVEL = 19
FOLDERS = ("match_logs", "gauntlet_logs", "duel_logs", "received_logs", "play_logs")


def number(text):
    try:
        return int(text)
    except ValueError:
        return float(text)


def nothing(text):
    """The old format's "-" is no value."""
    return None if text == "-" else text


def ident(text):
    return None if text == "-" else int(text)


def spell(text):
    """Spell names were written with _ for their spaces; chant ids have underscores of their own."""
    return text if text.startswith("chant:") else text.replace("_", " ")


def pages(text):
    return [] if text == "-" else [spell(p) for p in text.split("|")]


def need(rest, *counts):
    if len(rest) not in counts:
        raise ValueError("wrong number of fields")


def flag(text):
    return {"0": False, "1": True}[text]


def floor(text):
    return {"floor": True, "air": False}[text]


def point(text):
    x, y = text.split(",")
    return number(x), number(y)


def key_or_click(rest):
    if rest[0] == "mouse":
        need(rest, 4)
        x, y = point(rest[3])
        return "click", {"button": int(rest[1]), "down": {"down": True, "up": False}[rest[2]], "x": x, "y": y}
    if rest[0] != "key" or len(rest) < 3:
        raise ValueError("not a key")
    return "key", {"key": " ".join(rest[1:-1]), "down": {"down": True, "up": False}[rest[-1]]}


def seen(rest, extra=()):
    need(rest, 5, *extra)
    out = {"id": int(rest[0]), "class": rest[1], "owner": ident(rest[2]), "x": number(rest[3]), "y": number(rest[4])}
    return out


def common(kind, rest, text):
    """Lines that mean the same in every old recorder."""
    if kind == "K":
        return key_or_click(rest)
    if kind == "M":
        need(rest, 2)
        return "mouse", {"x": number(rest[0]), "y": number(rest[1])}
    if kind == "A":
        need(rest, 3)
        return "controls", {"move": int(rest[0]), "jump": flag(rest[1]), "buttons": int(rest[2])}
    if kind == "R":
        return "typed", {"text": text}
    if kind == "END" and not rest:
        return "end", {}
    return None


def match_record(kind, rest, text):
    """A line of the old MatchRecorder (matches, the gauntlet, network matches)."""
    found = common(kind, rest, text)
    if found:
        return found
    if kind == "HEAD":
        need(rest, 8)
        return "head", {"seed": number(rest[1]), "stage": number(rest[3]), "world": rest[5], "biome": rest[7]}
    if kind == "WZ":
        need(rest, 17, 20)
        out = {"id": int(rest[0]), "name": rest[1], "kind": rest[2], "level": int(rest[3]), "x": number(rest[4]), "y": number(rest[5]), "vx": number(rest[6]),
               "vy": number(rest[7]), "facing": number(rest[8]), "floor": floor(rest[9]), "stamina": number(rest[10]), "max_stamina": number(rest[11]),
               "flags": rest[12], "anim": rest[13], "goal": nothing(rest[14]), "target": ident(rest[15]), "cooldown": float(rest[16])}
        if len(rest) == 20:
            out.update(strength=float(rest[17]), caution=float(rest[18]), recharging=flag(rest[19]))
        return "wizard", out
    if kind == "S":
        need(rest, 9, 12)
        out = {"x": number(rest[0]), "y": number(rest[1]), "vx": number(rest[2]), "vy": number(rest[3]), "floor": floor(rest[4]), "stamina": number(rest[5]),
               "max_stamina": number(rest[6]), "drawing": flag(rest[7]), "anim": rest[8]}
        if len(rest) == 12:
            out.update(view_x=number(rest[9]), view_y=number(rest[10]), zoom=float(rest[11]))
        return "person", out
    if kind == "ST":
        need(rest, 2)
        states = {} if rest[1] == "-" else {name: float(left) for name, left in (s.rsplit(":", 1) for s in rest[1].split(","))}
        return "states", {"id": int(rest[0]), "states": states}
    if kind == "SAY":
        need(rest, 4)
        return "chant", {"id": int(rest[0]), "ritual": rest[1], "accuracy": float(rest[2]), "unfinished": flag(rest[3])}
    if kind == "BOOK":
        need(rest, 2)
        return "book", {"id": int(rest[0]), "pages": pages(rest[1])}
    if kind == "CAST":
        need(rest, 7)
        return "cast", {"id": int(rest[0]), "spell": spell(rest[1]), "targeting": rest[2], "x": number(rest[3]), "y": number(rest[4]), "aim": float(rest[5]),
                        "stamina": number(rest[6])}
    if kind == "MISS":
        need(rest, 1)
        return "misfire", {"id": int(rest[0])}
    if kind == "STROKE":
        need(rest, 5)
        return "stroke", {"id": int(rest[0]), "buttons": int(rest[1]), "gesture": nothing(rest[2]), "score": float(rest[3]),
                          "points": [list(point(p)) for p in rest[4].split(";") if p]}
    if kind == "DEC":
        need(rest, 5)
        scores = {spell(name): float(score) for name, score in (s.rsplit(":", 1) for s in rest[4].split(",") if s)}
        return "decision", {"id": int(rest[0]), "choice": None if rest[1] == "-" else spell(rest[1]), "gap": number(rest[2]), "sees": flag(rest[3]), "scores": scores}
    if kind == "HIT":
        need(rest, 7)
        return "hit", {"victim": int(rest[0]), "by": ident(rest[1]), "with": nothing(rest[2]), "amount": number(rest[3]), "max_stamina": number(rest[4]),
                       "x": number(rest[5]), "y": number(rest[6])}
    if kind == "HEAL":
        need(rest, 2)
        return "heal", {"id": int(rest[0]), "amount": float(rest[1])}
    if kind == "FALL":
        need(rest, 3)
        return "fall", {"id": int(rest[0]), "x": number(rest[1]), "y": number(rest[2])}
    if kind == "PAGE":
        need(rest, 3, 4)
        who = {"id": int(rest[0])} if len(rest) == 4 else {}
        who.update(page=spell(rest[-3]), x=number(rest[-2]), y=number(rest[-1]))
        return "page", who
    if kind == "TERR":
        need(rest, 2)
        return "terrain", {"width": int(rest[0]), "height": int(rest[1])}
    if kind == "TR":
        need(rest, 2)
        return "terrain_row", {"y": int(rest[0]), "runs": [[int(a) for a in run.split("-")] for run in rest[1].split(",")]}
    if kind == "OB":
        out = seen(rest, (6,))
        if len(rest) == 6:
            out["hp"] = number(rest[5])
        return "object", out
    if kind == "NEW":
        need(rest, 6)
        out = seen(rest[:5])
        out["shot"] = {"shot": True, "thing": False}[rest[5]]
        return "new", out
    if kind == "GONE":
        return "gone", seen(rest)
    if kind == "SNAP":
        return "snapshot", seen(rest)
    if kind == "DIG":
        need(rest, 4)
        return "dig", {"x": number(rest[0]), "y": number(rest[1]), "half_width": number(rest[2]), "depth": number(rest[3])}
    if kind == "WALLS":
        need(rest, 2)
        return "walls", {"left": number(rest[0]), "right": number(rest[1])}
    if kind == "DOUSE":
        need(rest, 2)
        return "douse", {"id": int(rest[0]), "toward": number(rest[1])}
    if kind == "ASTRAY":
        need(rest, 2)
        return "astray", {"id": int(rest[0]), "why": rest[1].replace("_", " ")}
    if kind == "G":
        word = rest[0]
        if word == "start":
            return "gauntlet", {"event": word, "course": " ".join(rest[1:-2]), "who": rest[-2], "level": int(rest[-1])}
        if word == "place":
            return "gauntlet", {"event": word, "index": int(rest[1]), "column": int(rest[2]), "name": " ".join(rest[3:])}
        if word == "back":
            need(rest, 5)
            return "gauntlet", {"event": word, "backs": int(rest[1]), "station": int(rest[2]), "column": int(rest[3]), "seconds": float(rest[4])}
        if word == "done":
            need(rest, 3)
            return "gauntlet", {"event": word, "seconds": float(rest[1]), "backs": int(rest[2])}
        if word == "left":
            need(rest, 3)
            return "gauntlet", {"event": word, "seconds": float(rest[1]), "station": int(rest[2])}
        if word == "station":
            need(rest, 3)
            return "gauntlet", {"event": word, "station": int(rest[1]), "seconds": float(rest[2])}
        if word == "rival":
            need(rest, 3)
            return "gauntlet", {"event": "rival_wakes", "seconds": float(rest[2])}
    raise ValueError("unknown line")


def duel_record(kind, rest, text):
    if kind == "ROUND":
        need(rest, 3)
        return "round", {"round": int(rest[0]), "seed": int(rest[1]), "level": int(rest[2])}
    if kind == "BOOK":
        need(rest, 2)
        return "book", {"who": rest[0], "pages": pages(rest[1])}
    if kind == "P":
        need(rest, 10, 11)
        who = rest[0]
        out = {"who": who, "x": number(rest[1]), "y": number(rest[2]), "vx": number(rest[3]), "vy": number(rest[4]), "stamina": number(rest[5]),
               "max_stamina": number(rest[6]), "drawing": flag(rest[7]), "floor": flag(rest[8])}
        if who == "person":
            need(rest, 11)
            out.update(mouse_x=number(rest[9]), mouse_y=number(rest[10]))
        else:
            need(rest, 10)
            out["status"] = rest[9].replace("_", " ")
        return "wizard", out
    if kind == "F":
        need(rest, 4)
        return "shot", {"owner": nothing(rest[0]), "class": rest[1], "x": number(rest[2]), "y": number(rest[3])}
    if kind == "C":
        need(rest, 2)
        return "cast", {"who": rest[0], "spell": spell(rest[1])}
    if kind == "M":
        need(rest, 1)
        return "misfire", {"who": rest[0]}
    if kind == "H":
        near = []
        for entry in rest[2:]:
            if entry == "-":
                continue
            what, at = entry.rsplit("@", 1)
            cls, owner = what.rsplit(":", 1)
            x, y = point(at)
            near.append({"class": cls, "owner": nothing(owner), "x": x, "y": y})
        return "hit", {"who": rest[0], "amount": number(rest[1]), "near": near}
    if kind == "END":
        need(rest, 1)
        return "end", {"winner": rest[0]}
    raise ValueError("unknown line")


def near_things(words):
    """The old PlayRecorder's list of what was near: "Name@x,y" or "Class by:Caster@x,y"."""
    out, name, by = [], None, None
    for word in words:
        if word == "nothing_near":
            continue
        head, sep, at = word.rpartition("@")
        text = head if sep else word
        if text.startswith("by:"):
            by = text[3:]
        else:
            name = text
        if sep:
            x, y = point(at)
            entry = {"what": name, "x": x, "y": y}
            if by is not None:
                entry["by"] = by
            out.append(entry)
            name, by = None, None
    return out


def placed(rest):
    """class x y [by:Caster]"""
    out = {"class": rest[0], "x": number(rest[1]), "y": number(rest[2])}
    if len(rest) > 3:
        out["by"] = rest[3][3:]
    return out


def play_record(kind, rest, text):
    found = common(kind, rest, text)
    if found:
        return found
    if kind == "START":
        return "start", {"folder": text}
    if kind == "WORLD":
        need(rest, 3)
        return "world", {"world": rest[0], "biome": rest[2]}
    if kind == "P":
        need(rest, 1)
        return "book", {"pages": pages(rest[0])}
    if kind == "S":
        need(rest, 9, 10)
        out = {"x": number(rest[0]), "y": number(rest[1]), "vx": number(rest[2]), "vy": number(rest[3]), "floor": floor(rest[4]), "stamina": number(rest[5]),
               "max_stamina": number(rest[6]), "drawing": flag(rest[7]), "pages": int(rest[8])}
        if len(rest) == 10:
            out["anim"] = rest[9]
        return "person", out
    if kind == "G":
        need(rest, 13)
        return "ground", {"below": [None if v == "x" else number(v) for v in rest]}
    if kind == "W":
        need(rest, 9)
        return "nearby_wizard", {"name": rest[0], "kind": rest[1], "x": number(rest[2]), "y": number(rest[3]), "stamina": number(rest[4]),
                                 "max_stamina": number(rest[5]), "wolf": rest[6] == "wolf", "fainted": rest[7] == "faint", "last_spell": spell(rest[8])}
    if kind == "E":
        need(rest, 4, 5)
        return "nearby", dict(group=rest[0], **placed(rest[1:]))
    if kind == "X":
        need(rest, 3, 4)
        return "new", placed(rest)
    if kind == "C":
        return "last_spell", {"spell": text}
    if kind == "D":
        return "hurt", {"amount": number(rest[0]), "near": near_things(rest[1:])}
    if kind == "N":
        if len(rest) < 4 or rest[1] != "fell":
            raise ValueError("not a fall")
        return "fall", {"name": rest[0], "by_you": rest[2] == "by_you", "near": near_things(rest[3:])}
    if kind in ("O", "V"):
        return "unknown", {"kind": kind, "data": text}
    raise ValueError("unknown line")


def convert_line(line, read_one):
    parts = line.split(" ")
    try:
        t = float(parts[0])
        kind, rest = parts[1], parts[2:]
        text = line.split(" ", 2)[2] if len(parts) > 2 else ""
        while rest and rest[-1] == "" and kind not in ("DEC", "HEAD", "WORLD", "W"):
            rest = rest[:-1]
        name, fields = read_one(kind, rest, text)
    except (ValueError, KeyError, IndexError):
        t = None
        try:
            t = float(parts[0])
        except ValueError:
            pass
        return {"t": t, "type": "unparsed", "line": line}
    return dict(t=t, type=name, **fields)


def destination(path):
    for ending in (".log.gz", ".log"):
        if path.endswith(ending):
            return path[: -len(ending)] + ".jsonl.zst"
    return None


def convert(path):
    """Returns (path, records, unparsed, bytes before, bytes after), or None if there was nothing to do."""
    out = destination(path)
    if out is None or os.path.exists(out):
        return None
    opener = gzip.open if path.endswith(".gz") else open
    with opener(path, "rt", encoding="utf-8", errors="replace", newline="") as f:
        lines = [line.rstrip("\r") for line in f.read().split("\n")]
    lines = [line for line in lines if line.strip("\0 ")]
    if not lines:
        return None
    first = lines[0].split(" ")
    kind = first[1] if len(first) > 1 else ""
    folder = os.path.basename(os.path.dirname(path))
    if kind == "START" or folder == "play_logs":
        read_one = play_record
    elif kind == "ROUND" or folder.startswith("duel"):
        read_one = duel_record
    else:
        read_one = match_record
    records = [convert_line(line, read_one) for line in lines]
    data = "".join(json.dumps(r, separators=(",", ":"), ensure_ascii=False) + "\n" for r in records).encode("utf-8")
    packed = zstandard.ZstdCompressor(level=LEVEL).compress(data)
    if zstandard.ZstdDecompressor().decompress(packed) != data:
        raise RuntimeError("did not unpack to what was packed: " + path)
    with open(out + ".part", "wb") as f:
        f.write(packed)
    stat = os.stat(path)
    os.utime(out + ".part", (stat.st_atime, stat.st_mtime))  # (the game keeps its folder under a size by removing the oldest)
    os.replace(out + ".part", out)
    return path, len(records), sum(r["type"] == "unparsed" for r in records), stat.st_size, len(packed)


def old_logs(folder):
    if not os.path.isdir(folder):
        return []
    return [os.path.join(folder, name) for name in sorted(os.listdir(folder)) if destination(name)]


def main():
    if len(sys.argv) > 1:
        folders = [sys.argv[1]]
    else:
        user = os.path.join(os.environ.get("APPDATA", ""), "Godot", "app_userdata", "wizard-game")
        folders = [os.path.join(user, name) for name in FOLDERS]
    for folder in folders:
        paths = old_logs(folder)
        with concurrent.futures.ProcessPoolExecutor() as pool:
            done = [result for result in pool.map(convert, paths) if result]
        before, after = sum(r[3] for r in done), sum(r[4] for r in done)
        print("%-14s %4d of %4d logs converted: %9d records (%d unparsed), %7.1f MB -> %6.2f MB" % (
            os.path.basename(folder), len(done), len(paths), sum(r[1] for r in done), sum(r[2] for r in done), before / 1e6, after / 1e6))


if __name__ == "__main__":
    main()
