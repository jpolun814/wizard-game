# Testing and verifying: do this every time

You can't play the game by hand, so you must prove things in other ways. The owner notices when something was
claimed and not checked. **There is one command: `python tools/test.py`** (built 2026-11-20 at the owner's request: "I only want to build this once").

## The one command

```
python tools/test.py                 unit tests, then the quick integration checks (about 3 minutes)
python tools/test.py --unit          only the unit tests (about 7 seconds)
python tools/test.py --changed       the unit tests, and only the checks that mention a class or file you changed (git status)
python tools/test.py --full          everything, the slow checks (matches, network) too
python tools/test.py --pictures      also compare the reference pictures (opens a window for a minute)
python tools/test.py --quarantined   also run the checks known to fail
python tools/test.py pond sphere     only the checks with these words in their names
```

It runs the unit tests first and stops if one fails; counts any `SCRIPT ERROR` as a failure whatever a check printed; leaves out the quarantined checks;
and ends with one summary (what failed, the error text, the log's path, the slowest checks). Exit code is the number of failures. Run it before you say
anything is done, and put the result in your report.

## Every check comes out the same every time (2026-11-25)

The owner: "good tests should never ever be flaky, because there's no reason for them to be. tests shouldn't rely on expected performance or compute capacity or timing or
network ports." Until then 56 of the 150 checks had failed once and passed again, for causes they shared and no one check could be cured of. Now:

| What used to differ | What holds now | Where |
|---|---|---|
| the dice (a different game every run) | every run starts from a seed (`WIZARD_SEED`, 1) | `scripts/core/steady_run.gd`, the first autoload |
| the length of a frame, the real clock | frames of a fixed length; nothing in the game reads the real clock to decide anything | `--fixed-fps 60`, `rules_check` |
| loading on other cores, sounds that end when the sound card says | not done, or timed by the game, in a test | `Warmup`, `Sfx` (`SteadyRun.on`) |
| the person's own save folder, shared by every check at once | an empty one for each check, thrown away after | `tools/steady.py` |
| files another session was writing | a private copy of the project, as it was when the run began | `steady.project_copy` |
| network checks in real time, over fixed ports | the copies go frame by frame together, through the runner (`SteadyPeer` stands in for ENet) | `Hub` in `steady.py`, `tests/support/` |
| a deadline on the clock | a check is stuck when it has done far too much work, or none at all for minutes | `steady.run_copies` |
| a second try, and excuses for crashes | run once: a check that fails has failed | `run_checks.run_one` |

- **`python tools/run_checks.py --twice [names]`** runs each check twice with the same dice and compares them frame by frame (places, stamina, the number of nodes, a throw of the
  dice): it names the first frame they part at. **Run it on a new check, and on anything that looks flaky: they must never part.** `WIZARD_TRACE_EVERY=1` traces every frame.
  It found a real bug the day it was made: a portal's way out was drawn from an object's id in memory, which no two machines of a match share.
- **`python tools/run_checks.py --seeds 2-6 [names]`** plays five other games. The seed is fixed so that a result can be repeated, not so that a check may pass by luck: a check that
  holds only for seed 1 is badly written, or has found a bug that shows in some games only.
- **Writing one.** Extend `Check`, or `NetDriver` for a network check. Wait for the thing itself (`_until(condition, "what")`), or for a number of frames when it is how long something
  lasts that is being checked. Put away whatever is not being checked (rivals, weather) instead of hoping it stays out of the way. Compare with what was so before, not with a number that
  the dice may change. Say PASS for each thing that held: a check that says nothing fails. Never judge speed: how fast the game runs is measured by hand, on a machine doing nothing else.
- **A network check** names its roles in `run_checks.py` (`"host,client"`, `"server,client"`); each is one copy of the game. A message arrives one frame after it was sent. Real ENet is
  used only by the game itself.
- A check can still fail after a change that has nothing to do with it, when it throws the dice in a new order. If it then holds for most `--seeds` and not for one, it is leaning on luck: cure the check.

**Logs:** each run writes into a folder of its own (the path is printed first; the last twelve are kept). The checks' times, which decide the order they start in, are kept one level up
(`times.json`). **The AI drills are in `--full` only**: run `python tools/test.py --full ai_drills` after a change to `scripts/brain/`.

**Is the AI better? (`tools/ai_trial.py`; read its header).** `before` sets the brain against the one before the 2026-11-30 rewrite (`tests/yardstick/`) in rungs of
growing cost: `duel`, `quad` (2 against 2) and `royale` (4 against 4), each world played twice with the seats swapped, stopping on a sequential test. `none` is an A/A
test and must come out even. Each test adds a line to `reports/ai_tests.jsonl`.

## Rules that keep the suite worth having

- **A red suite is never normal.** A check that fails for a known reason goes in `tools/quarantine.json` WITH the reason (it still runs under `--quarantined`, and is reported
  when it starts passing). Nothing is quarantined without a reason written down. Today: nothing is quarantined (the list is empty).
- **A check must be proved able to fail.** After writing one, break the thing it guards (comment out the fix) and watch it go red, then put the fix back. The lifecycle check,
  the laws matrix and the pictures were each proved this way; the matrix's first version passed for the wrong reason (clouds that die on their own), which is why it has controls.
- **A check that does not give the same answer twice is a bug in the check or in the game.** `--twice` says where the two runs part: find what differs there. Never add a retry, a longer wait or a looser bar.
- **Prefer the sweep to a hand-picked case.** If a rule holds for every spell, loop over `SpellData.SPELLS` rather than naming three.
- **Sound:** a check can say a cue was asked for (`Sfx.recording`, `Sfx.heard`), how often and at what level; it cannot say how it sounds. That stays with the owner's ears.
- **A bug the suite found when it was built:** wind never reached a Spore Puff (the cloud's origin is at the world's); a cloud now says where it is with `extent()`.

## The minimum after any change

1. `python tools/test.py` (or `--changed` while you work). After adding or changing any png, ogg or wav run `godot --headless --path . --import` first.
2. If it is something visible: `python tools/test.py --pictures`, and open the differences it writes.
3. Say plainly what no check can see (sound, how the controls feel).


**Everything else** (the four layers, the static checks, every check and how to run it alone, showcase scenarios, writing a check that casts in a world, picture tests): `07b_testing_reference.md`.
