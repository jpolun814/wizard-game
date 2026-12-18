# Testing and verifying: do this every time

You can't play the game by hand, so you prove things another way. The owner notices when something was claimed and not checked. **There is one command: `python tools/test.py`.**
The old suite (150 integration checks, its runner, its pictures) was deleted by the owner on purpose on 2026-12-05 and rebuilt from scratch; the old chapter is in
`docs/archive/29_07_testing_before_rebuild_2026-12-06.md` and `29_07b_...`. Read the archive only if the owner asks.

## The one command

```
python tools/test.py                  everything: must stay under 10 minutes on this PC (5 Godot processes at once)
python tools/test.py --fast           static scans, lint, units, audits (well under a minute)
python tools/test.py --changed        the fast layers, plus the scene tests that mention a script you changed (git status)
python tools/test.py geyser           only the jobs whose names contain a word
python tools/test.py --layer soak     one layer
python tools/test.py --seed 7         another seed (the default is 1): a good test passes on any seed
```

It ends with one summary: each layer's count, each failure with its reason and the log's path, the slowest jobs and the total time. A red layer never stops the run. The exit code is
the number of failed jobs. A **SCRIPT ERROR** or an engine **ERROR** line anywhere in a job fails it, except the few shutdown messages in `tests/engine_error_ignore.txt`.

## The layers

static (Python scans of the files: the dice rule, resources exist, ...), lint (gdlint, default rules), unit, audit (a loop over every spell, chant, creature...), scene,
spells (every spell and chant cast in a real scene), determinism (same seed, same world), soak (a real 8-wizard AI match in each of the nine biomes, 30 game seconds, hardest
level; fails on an error, a wizard that makes no progress for 20 game seconds, a number that is not a number, a wizard outside the world, nodes piling up).
`31_new_test_suite.md` has the recipe for each layer, the example to copy, the work list and the rules.

## Rules every test follows

- **Rules, not numbers**: a test asserts what CLAUDE.md or the data says must hold, never a figure the owner may retune.
- **A loop over everything**, so a spell added tomorrow is tested tomorrow. A loop collects every problem and asserts once, naming each item.
- **Same every time**: start from the seed, wait for frames or for the thing itself, never the clock. No retry, no longer wait, no looser bar.
- **Say what you could not test**: sound (a cue was asked for, not how it sounds) and controls (a key is bound, not how it feels) stay with the owner.
- Keys and mouse do not work headless: a wizard is driven through `wizard.tape_in` (`tests/support/suite_tape.gd`); scenes are opened with `tests/support/suite_room.gd`.

## Every job is isolated

Each Godot process the runner starts has its own empty save folder (`APPDATA` points at a new one), so a test cannot touch the owner's real saves; and starts from one seed
(`WIZARD_SEED`) with frames of fixed length (`--fixed-fps 60`). A job is stuck only when it has stood still for a while (no processor time) or has used far more processor time than it can need; the clock never decides it (tools/steady.py, `Watch`), so a busy computer makes a run slower, not red. (The old runner also made a private copy of the
project for each process; the new one does not: the project is 1.4 GB. Do not edit scripts while a run is going.)

## The minimum after any change

1. `python tools/test.py` (or `--changed` while you work). After adding or changing any png, ogg or wav run `godot --headless --path . --import` first.
2. Put what is red, and why, in your report. Open bugs and red tests are GitHub issues (`gh issue list`); `docs/handoff/31b_bugs_found.md` is the history of closed ones.
3. Say plainly what no test can see (sound, how the controls feel, how anything looks: pictures are no longer compared; look at them yourself).

4. Scene tests describe the room they need (a unit test if it needs no tree, a designed room on `tests/support/suite_stage.tscn` otherwise, a
   seeded world only where the world is the subject). Do not fit a test to a seeded world or to the waiting room. The rules, the opt-ins and their
   proofs are in `31_new_test_suite.md`, "Design the room".
