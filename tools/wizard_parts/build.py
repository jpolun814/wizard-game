"""Renders every variant of every slot into a frame-aligned sprite sheet + writes manifest.json.
usage: python build.py [out_dir] [slot ...] [--full]   (default out_dir: art_source/parts_sheets). Then run atlas.py and tools/make_part_frames.gd.

Only the animations that changed are drawn again; the rest are taken from the sheets already there. An animation has changed when its poses have (state.json
keeps a fingerprint of each). EVERYTHING is drawn when the drawing code (DRAWING_CODE) has changed, when there is no state.json, with --full or with slot names.
state.json is only put in place by rebuild_all.py once the sheets are packed too, so a run that is cut off leaves none and the next one draws everything."""
import hashlib
import itertools
import json
import os
import sys
import time
from multiprocessing import Pool

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from parts import (SLOTS, OPTIONS, KEY, KEY_RAMP, SLOT_PALETTE, SPELLS, SKINS, HAIRS, COLORS, TRIMS, BOOTS,
                   variant_key, render_layer, W, H, head_point, skeleton, HAT_NO_COLOR)  # noqa: E402
from poses import ANIMS, all_frames  # noqa: E402

COLS = 9
DRAWING_CODE = ("parts.py", "rig.py")  # what turns a pose into pixels: the pose files are not listed, as their poses are fingerprinted one by one
DEFAULT = {k: v[0] for k, v in OPTIONS.items()}


def sheet_size(n):
    return COLS * W, ((n + COLS - 1) // COLS) * H


def variants(slot):
    deps = dict(SLOTS)[slot]
    seen = {}
    for combo in itertools.product(*[OPTIONS[d] for d in deps]):
        cfg = dict(DEFAULT)
        cfg.update(zip(deps, combo))
        key = variant_key(slot, cfg)
        if key is not None:
            seen.setdefault(key, cfg)
    return seen


def aliases(slot, written):
    """For every choice of the slot's options that is drawn in another choice's file: choice -> file."""
    deps = dict(SLOTS)[slot]
    out = {}
    for combo in itertools.product(*[OPTIONS[d] for d in deps]):
        cfg = dict(DEFAULT)
        cfg.update(zip(deps, combo))
        key, full = variant_key(slot, cfg), "-".join(combo)
        if key is not None and key != full and key in written:
            out[full] = key
    return out


_FRAMES = None


def cell(k):
    x, y = (k % COLS) * W, (k // COLS) * H
    return slice(y, y + H), slice(x, x + W)


def drawing_fingerprint():
    h = hashlib.sha1()
    for name in DRAWING_CODE:
        h.update(open(os.path.join(HERE, name), "rb").read().replace(b"\r\n", b"\n"))
    return h.hexdigest()


def animation_table(frames):
    """name -> [first frame, number of frames, fingerprint of its poses], in sheet order."""
    table = {}
    for k, (name, i, p, extra) in enumerate(frames):
        entry = table.setdefault(name, [k, 0, hashlib.sha1()])
        entry[1] += 1
        entry[2].update(json.dumps([i, p, extra], sort_keys=True, default=float).encode())
    return {name: [start, count, h.hexdigest()] for name, (start, count, h) in table.items()}


def job(args):
    global _FRAMES
    slot, key, cfg, out, kept = args  # kept: new frame number -> frame number in the sheet already there
    if _FRAMES is None:
        _FRAMES = all_frames()
    path = os.path.join(out, slot, key + ".png")
    old = np.array(Image.open(path).convert("RGBA")) if kept and os.path.exists(path) else None
    sw, sh = sheet_size(len(_FRAMES))
    sheet = np.zeros((sh, sw, 4), np.uint8)
    for k, (_, i, p, extra) in enumerate(_FRAMES):
        if old is not None and k in kept:
            sheet[cell(k)] = old[cell(kept[k])]
        else:
            sheet[cell(k)] = render_layer(slot, p, extra, cfg, i, use_key=True)
    if not sheet[..., 3].any():
        return slot, key, False
    if old is None or not np.array_equal(old, sheet):
        os.makedirs(os.path.join(out, slot), exist_ok=True)
        Image.fromarray(sheet, "RGBA").save(path, compress_level=1)  # scratch sheets: fast save, atlas.py packs them
    return slot, key, True


def write_tips(out):
    """tips.json: where a shot leaves each weapon, in every frame of every animation, as the rig knows it (`head_point`). The game reads it
    (`PartFrames.tip_of`) instead of guessing from the picture. Each entry is [x, y] from the middle of the frame, or null where the wizard holds no weapon
    (or its light is hidden) and a shot leaves the mouth. Facing left, the game turns x round."""
    frames = all_frames()
    skeletons = [skeleton(p) if p["staff"] else None for _, _, p, _ in frames]
    tips = {}
    for weapon in OPTIONS["weapon"]:
        table = {}
        for (anim, i, p, _), g in zip(frames, skeletons):
            if g is None or p.get("no_gem"):
                spot = None
            else:
                x, y = head_point(p, g, weapon)
                spot = [round(x + 0.5 - W / 2, 2), round(y + 0.5 - H / 2, 2)]
            table.setdefault(anim, []).append(spot)
        tips[weapon] = table
    json.dump(tips, open(os.path.join(out, "tips.json"), "w"), separators=(",", ":"))


def main():
    args = [a for a in sys.argv[1:] if a != "--full"]
    full = "--full" in sys.argv
    out = os.path.abspath(args[0] if args else os.path.join(HERE, "..", "..", "art_source", "parts_sheets"))
    only = args[1:]  # optional: limit to some slots

    now = dict(drawing=drawing_fingerprint(), animations=animation_table(all_frames()))
    state_path = os.path.join(out, "state.json")
    state = None
    if os.path.exists(state_path):
        state = json.load(open(state_path))
        os.remove(state_path)  # (until the sheets are drawn and packed again, they cannot be trusted)
    kept, reuse = {}, set()
    if state and not full and not only and state["drawing"] == now["drawing"]:
        for name, (start, count, print_) in now["animations"].items():
            old = state["animations"].get(name)
            if old and old[1] == count and old[2] == print_:
                reuse.add(name)
                kept.update({start + i: old[0] + i for i in range(count)})
    changed = [a for a in now["animations"] if a not in reuse]
    print(f"drawing {len(changed)} of {len(now['animations'])} animations" + (": " + " ".join(changed) if reuse else " (everything)"), flush=True)
    os.makedirs(out, exist_ok=True)
    if not only:
        json.dump(now, open(os.path.join(out, "state.pending.json"), "w"))

    tasks = []
    for slot, _ in SLOTS:
        if only and slot not in only:
            continue
        for key, cfg in variants(slot).items():
            tasks.append((slot, key, cfg, out, kept))
    t0 = time.time()
    written = {}
    with Pool(max(1, os.cpu_count() - 1)) as pool:
        for n, (slot, key, ok) in enumerate(pool.imap_unordered(job, tasks), 1):
            if ok:
                written.setdefault(slot, []).append(key)
            if n % 25 == 0:
                print(f"{n}/{len(tasks)}  {time.time() - t0:.0f}s", flush=True)
    frames, start = {}, 0
    for name, n, _, fps, loop in ANIMS:
        frames[name] = dict(start=start, count=n, fps=fps, loop=loop)
        start += n
    sw, sh = sheet_size(start)
    manifest_path = os.path.join(out, "manifest.json")
    old = {}
    if only and os.path.exists(manifest_path):
        old = json.load(open(manifest_path))["slots"]
    slots = []
    for slot, deps in SLOTS:
        keys = sorted(written.get(slot, [])) if (not only or slot in only) else next(
            (s["variants"] for s in old if s["name"] == slot), [])
        slots.append(dict(name=slot, depends_on=deps, variants=keys, alias=aliases(slot, set(keys))))
    manifest = dict(
        frame_size=[W, H], columns=COLS, sheet_size=[sw, sh], frame_count=start,
        feet="bottom row of the frame, centred at x=127; the figure faces right",
        animations=frames,
        options=OPTIONS,
        hat_no_color=list(HAT_NO_COLOR),  # hats with no color of their own: the game keeps the same list (PartsLook.HAT_NO_COLOR) and parts_check compares them
        key_ramp=[list(c) for c in KEY_RAMP],
        slot_palette=SLOT_PALETTE,
        palettes=dict(
            skin={k: [list(c) for c in v] for k, v in SKINS.items()},
            hair_color={k: [list(c) for c in v] for k, v in HAIRS.items()},
            beard_color={k: [list(c) for c in v] for k, v in HAIRS.items()},
            color={k: [list(c) for c in v["main"]] for k, v in COLORS.items()},
            trim={k: [list(c) for c in v] for k, v in TRIMS.items()},
            hat_color={k: [list(c) for c in v["main"]] for k, v in COLORS.items()},
            boots={k: [list(c) for c in v] for k, v in BOOTS.items()},
        ),
        magic=dict(slot="magic", key_greys=[list(k) for k in KEY], white=[255, 255, 255],
                   rule="each pixel of the magic slot is one of these greys; replace by the cast spell's ramp "
                        "(near-white, light, mid, deep); pure white stays white. See godot/magic_ramp.gdshader.",
                   example_spells={k: [list(c) for c in v] for k, v in SPELLS.items()}),
        slots=slots,
        file_pattern="<slot>/<variant>.png where <variant> joins the slot's depends_on option values with '-' "
                     "unless the slot's `alias` table sends that choice to another file (choices that draw the same picture share one). A missing file means that slot is empty for that choice.",
        draw_order="slots are listed back to front",
    )
    json.dump(manifest, open(manifest_path, "w"), indent=1)
    write_tips(out)
    print(f"done: {sum(len(v) for v in written.values())} sheets in {time.time() - t0:.0f}s -> {out}")


if __name__ == "__main__":
    main()
