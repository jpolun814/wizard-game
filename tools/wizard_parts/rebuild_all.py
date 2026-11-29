"""Runs the WHOLE character-parts pipeline, in the right order, so nothing is forgotten. Run from anywhere:

    python tools/wizard_parts/rebuild_all.py              # what changed (everything if the drawing code changed: about 40 minutes)
    python tools/wizard_parts/rebuild_all.py hat weapon   # only these slots' sheets are redrawn and remade
                                                          # (previews, reference and checks still run)
    options: --full  --no-pack  --no-aseprite  --no-check
             --game-only   steps 1 to 4 alone: only what the game reads (art/parts), for the pipeline and a fresh clone. It leaves the reference as committed.

art/parts, the drawn creatures' art, art_source/mob_sheets, art_source/parts_sheets (all but reference/) and the previews are NOT in the repository (.gitignore): this script makes them.

Steps (docs/handoff/20_making_wizard_parts.md explains each):
 1. build.py           draw the sheets            -> art_source/parts_sheets/<slot>/<variant>.png + manifest.json
 2. (full builds only) delete the files of variants that no longer exist
 3. copy manifest.json and tips.json             -> art/parts/ (the game reads these copies; tips.json is where a shot leaves each weapon)
 4. the game's own files, from the sheets:
      atlas.py                 trimmed texture atlases   -> art/parts/<slot>/<variant>.png (+ the frame tables beside the sheets, .json)
      skeleton.py, knight.py,  the drawn creatures       -> art_source/mob_sheets/<name>/, art/mobs/<name>/ or art/chars/bear/
      bear.py, giant.py,
      goblin.py, sentinel.py
      godot --import           Godot takes the atlases in
      tools/make_part_frames.gd   the SpriteFrames       -> art/parts/<slot>/<variant>.res
 5. make_test.py       compose the test character + lineup from the sheets, write the preview GIFs
                                                  -> art_source/wizard_parts_preview/
 6. copy the test character's sheet + config      -> art_source/parts_sheets/reference/ (parts_check compares to it)
 7. layered.lua        a layered .aseprite of the test character (Aseprite, batch mode)
 8. edge_check.py      nothing may touch the frame edge
 9. tests/checks/parts_check.tscn                 the game's own check of the parts (Godot, headless)
"""
import json
import os
import shutil
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
GAME = os.path.normpath(os.path.join(HERE, "..", ".."))
SHEETS = os.path.join(GAME, "art_source", "parts_sheets")
PACKED = os.path.join(GAME, "art", "parts")
PREVIEW = os.path.join(GAME, "art_source", "wizard_parts_preview")
GODOT = os.environ.get("GODOT", "C:/Users/Jordan Polun/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe")
ASEPRITE = os.environ.get("ASEPRITE", "C:/Users/Jordan Polun/Desktop/aseprite/build/bin/aseprite.exe")


def step(title, command, cwd=HERE, must=True):
    print(f"\n=== {title}\n    {' '.join(command)}", flush=True)
    result = subprocess.run(command, cwd=cwd)
    if result.returncode != 0 and must:
        sys.exit(f"FAILED: {title} (exit {result.returncode})")
    return result.returncode == 0


def main():
    args = sys.argv[1:]
    flags = {a for a in args if a.startswith("--")}
    slots = [a for a in args if not a.startswith("--")]
    py = sys.executable

    step("1. draw the sheets", [py, "build.py", SHEETS] + slots + (["--full"] if "--full" in flags else []))

    manifest = json.load(open(os.path.join(SHEETS, "manifest.json")))
    if not slots:
        print("\n=== 2. remove variants that no longer exist")
        for s in manifest["slots"]:
            keep = set(s["variants"])
            for folder, exts in ((os.path.join(SHEETS, s["name"]), (".png", ".json")),
                                 (os.path.join(PACKED, s["name"]), (".png", ".png.import", ".res", ".parts"))):
                if not os.path.isdir(folder):
                    continue
                for f in os.listdir(folder):
                    stem, dot, ext = f.partition(".")
                    if dot + ext in exts and (stem not in keep or ext == "parts"):
                        os.remove(os.path.join(folder, f))
                        print("    removed stale", os.path.join(folder, f))

    print("\n=== 3. copy manifest.json into art/parts")
    os.makedirs(PACKED, exist_ok=True)
    shutil.copyfile(os.path.join(SHEETS, "manifest.json"), os.path.join(PACKED, "manifest.json"))
    shutil.copyfile(os.path.join(SHEETS, "tips.json"), os.path.join(PACKED, "tips.json"))  # where a shot leaves each weapon

    if "--no-pack" not in flags:
        step("4a. pack the atlases", [py, "atlas.py"] + slots)
        for creature in ("skeleton", "knight", "bear", "giant", "goblin", "sentinel"):
            step(f"4a. draw the {creature}", [py, creature + ".py"])
        step("4b. import them", [GODOT, "--headless", "--path", ".", "--import"], cwd=GAME)
        step("4c. make the SpriteFrames", [GODOT, "--headless", "--path", ".", "-s", "tools/make_part_frames.gd", "--"] + slots, cwd=GAME)
        pending = os.path.join(SHEETS, "state.pending.json")
        if not slots and os.path.exists(pending):  # drawn and packed: the next run may keep what has not changed
            os.replace(pending, os.path.join(SHEETS, "state.json"))

    if "--game-only" in flags:
        return

    step("5. compose the test character, write the preview GIFs",
         [py, "make_test.py", os.path.join(PREVIEW, "gifs"), os.path.join(PREVIEW, "test_character")])

    print("\n=== 6. refresh the reference parts_check compares against")
    ref = os.path.join(SHEETS, "reference")
    os.makedirs(ref, exist_ok=True)
    for f in ("test_character_sheet.png", "test_character.json"):
        shutil.copyfile(os.path.join(PREVIEW, "test_character", f), os.path.join(ref, f))

    if "--no-aseprite" not in flags and os.path.exists(ASEPRITE):
        tc = os.path.join(PREVIEW, "test_character")
        step("7. layered .aseprite of the test character",
             [ASEPRITE, "-b", "--script-param", "layers=" + os.path.join(tc, "layers.txt"), "--script-param",
              "anims=" + os.path.join(tc, "anims.txt"), "--script-param", "out=" + os.path.join(tc, "test_character.aseprite"),
              "--script", os.path.join(HERE, "layered.lua")], must=False)

    step("8. edge check", [py, "edge_check.py"])

    if "--no-check" not in flags:
        step("9. the game's parts check", [GODOT, "--headless", "--path", ".", "tests/checks/parts_check.tscn"], cwd=GAME,
             must=False)
    print("\nDone. Look at the GIFs in art_source/wizard_parts_preview/gifs before calling it finished.")


if __name__ == "__main__":
    main()
