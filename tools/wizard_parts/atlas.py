"""Packs each drawn sheet (art_source/parts_sheets/<slot>/<variant>.png) into a trimmed texture atlas the game ships, with the usual table of where each frame is:

    art/parts/<slot>/<variant>.png               the atlas: every different picture once, cut to what is drawn in it
    art_source/parts_sheets/<slot>/<variant>.json   the frame table, in Aseprite's "JSON hash" layout (also TexturePacker's): frame, spriteSourceSize,
                                                    sourceSize, duration, and the animations as frameTags

tools/make_part_frames.gd turns the two into a Godot SpriteFrames resource. A sheet older than its atlas is not packed again.
usage: python atlas.py [slot ...]"""
import json
import os
import sys
from multiprocessing import Pool

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.normpath(os.path.join(HERE, "..", ".."))
SHEETS = os.path.join(GAME, "art_source", "parts_sheets")
PACKED = os.path.join(GAME, "art", "parts")
WIDTH = 1024  # of an atlas; its height is whatever the pictures need
# Godot's import settings for an atlas, written before Godot first sees it (it fills in the rest). Without them the project's default would add smaller copies
# (mipmaps) of every atlas, half as much again of memory and file, which a wizard drawn at its own size never uses.
IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

mipmaps/generate=false
"""


def pack(sheet, manifest, border=0):
    """The atlas of one sheet (an RGBA array) and, for each frame of it, (where its picture is in the atlas, where that picture goes in the frame).
    border: clear pixels kept round each picture, as far as the frame goes (the usual "trim padding")."""
    w, h = manifest["frame_size"]
    columns = manifest["columns"]
    pictures, frames = {}, []
    for k in range(manifest["frame_count"]):
        x, y = (k % columns) * w, (k // columns) * h
        cell = sheet[y:y + h, x:x + w]
        ys, xs = np.nonzero(cell[..., 3])
        if len(ys) == 0:
            frames.append((None, 0, 0))
            continue
        left, top = max(0, int(xs.min()) - border), max(0, int(ys.min()) - border)
        crop = cell[top:ys.max() + 1 + border, left:xs.max() + 1 + border]
        same = (crop.shape, crop.tobytes())
        pictures[same] = crop
        frames.append((same, left, top))
    # Shelves, tallest first, a clear pixel between pictures. The first pixel of the first shelf stays clear: it is what a blank frame shows.
    place, px, py, shelf = {}, 2, 0, 1
    for same, crop in sorted(pictures.items(), key=lambda item: (-item[1].shape[0], -item[1].shape[1], item[0][1])):
        ch, cw = crop.shape[:2]
        if px + cw + 1 > WIDTH:
            px, py, shelf = 0, py + shelf + 1, 0
        place[same] = (px, py, cw, ch)
        px, shelf = px + cw + 1, max(shelf, ch)
    atlas = np.zeros((py + shelf, WIDTH, 4), np.uint8)
    for same, (x, y, cw, ch) in place.items():
        atlas[y:y + ch, x:x + cw] = pictures[same]
    return atlas, [(place[same] if same else (0, 0, 1, 1), (ox, oy)) for same, ox, oy in frames]


def table(variant, atlas, frames, manifest):
    """The frame table in the JSON hash layout."""
    w, h = manifest["frame_size"]
    durations, tags = {}, []
    for name, spec in manifest["animations"].items():
        tag = dict(name=name, direction="forward", **{"from": spec["start"], "to": spec["start"] + spec["count"] - 1})
        if not spec["loop"]:
            tag["repeat"] = "1"
        tags.append(tag)
        for k in range(spec["start"], spec["start"] + spec["count"]):
            durations[k] = round(1000.0 / spec["fps"])
    rows = {}
    for k, ((x, y, cw, ch), (ox, oy)) in enumerate(frames):
        rows[str(k)] = dict(frame=dict(x=x, y=y, w=cw, h=ch), rotated=False, trimmed=True, spriteSourceSize=dict(x=ox, y=oy, w=cw, h=ch),
                            sourceSize=dict(w=w, h=h), duration=durations[k])
    return dict(frames=rows, meta=dict(app="tools/wizard_parts/atlas.py", version="1", image=variant + ".png", format="RGBA8888",
                                       size=dict(w=atlas.shape[1], h=atlas.shape[0]), scale="1", frameTags=tags))


def job(args):
    slot, variant, manifest = args
    sheet = os.path.join(SHEETS, slot, variant + ".png")
    image = os.path.join(PACKED, slot, variant + ".png")
    data = os.path.join(SHEETS, slot, variant + ".json")
    settings = image + ".import"
    if not os.path.exists(settings) or "mipmaps/generate=false" not in open(settings).read():
        os.makedirs(os.path.dirname(image), exist_ok=True)
        open(settings, "w").write(IMPORT)
    if all(os.path.exists(p) and os.path.getmtime(p) >= os.path.getmtime(sheet) for p in (image, data)):
        return False
    atlas, frames = pack(np.array(Image.open(sheet).convert("RGBA")), manifest)
    os.makedirs(os.path.dirname(image), exist_ok=True)
    Image.fromarray(atlas, "RGBA").save(image)
    json.dump(table(variant, atlas, frames, manifest), open(data, "w"), separators=(",", ":"))
    return True


def main():
    manifest = json.load(open(os.path.join(SHEETS, "manifest.json")))
    only = sys.argv[1:]
    tasks = [(s["name"], v, manifest) for s in manifest["slots"] if not only or s["name"] in only for v in s["variants"]]
    with Pool(max(1, os.cpu_count() - 1)) as pool:
        packed = 0
        for n, did in enumerate(pool.imap_unordered(job, tasks, chunksize=4), 1):
            packed += did
            if n % 500 == 0:
                print(f"{n}/{len(tasks)}", flush=True)
    print(f"atlases: {packed} packed, {len(tasks) - packed} already up to date")


if __name__ == "__main__":
    main()
