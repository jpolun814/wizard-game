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

**Is the AI better? (`tools/ai_trial.py`, 2026-11-24; read its header).** One change against the brain without it, in rungs of growing cost: `duel` (1 against 1, for
fighting alone), `quad` (2 against 2 in a match of four on worlds half as wide, `players=4 width=0.5`; the main screen) and `royale` (4 against 4, to confirm). Groups are
equal, each world is played twice with the groups' seats swapped (a mirrored pair), every rung has a fixed list of worlds, and it stops when a sequential test (SPRT, as
chess engines are tested) says PASS or FAIL. It decides on mean place, vetoes a change that wins less, and reports winner-weighted points. `none` is an A/A test (must come out
even) and `legacy` sets the brain against the frozen old one. Each test adds a line to `reports/ai_tests.jsonl`; `recheck` plays every past PASS again on new worlds; `--logs`
names the worst games' match logs (`tools/replay_match.py`, `tools/analyze_royales.py`). The old `tools/ai_ab.py` (one seat of eight against its neighbor) is superseded:
it threw away six of the eight places and was too noisy.

## The four layers

1. **Unit tests** (`tests/unit/*_test.gd`, gdUnit4 in `addons/gdUnit4`, no world, milliseconds). Pure rules and data audits: `spell_data_test` (every spell is complete:
   school, a gesture that can be drawn, a description with no team words, figures or British spelling, a positive cost, cost and damage lines in form, states that exist, an
   effect that loads) and `laws_test` (`Damage` and `Substances` on a stand-in body). Add a `*_test.gd` for any new rule; a data rule that must hold for every spell, mob
   or sound goes here as a loop, so it covers things added later. Write assertions with `override_failure_message` naming the item (a loop that fails must say which).
   Run one alone: `godot --headless --path . -s -d res://addons/gdUnit4/bin/GdUnitCmdTool.gd --add res://tests/unit/NAME_test.gd --ignoreHeadlessMode`.
2. **Sweeps and matrices** (scene checks that cover EVERYTHING by construction, so a new spell is tested the day its data file is added):
   - `spell_sweep_check`: casts every spell through the real caster in the waiting room (the spell's own picture), and for each checks that it is read as itself, makes a
     sound (and no one sound piles up), changes the world or the caster, and prints no script error. `-- leak=1` also follows each for forty seconds to see that what it made
     goes (slow; run it now and then; the spells that stay on purpose are `LASTING`). `-- groups=1` prints which law groups each spell's nodes join. `-- only=NAME`, `-- shard=0/4`.
   - `laws_matrix_check`: every spell that makes water against every spell that makes fire; every wind against every cloud and flare; a Barrier against every shot. Each has
     a control (the cloud left alone must still be there). The geometry is the hard part: a directional spell leaves the caster, a flare follows the caster, a cloud's origin
     is not where it is (`extent()`); the check stands the caster and holds the flare so that the two meet.
   - `lifecycle_check`: each place (the waiting room reloaded exactly as R does it, the tutorial, three worlds) built, noted (width, ponds, counts), rebuilt three times and
     noted again; any difference fails. This would have caught the waiting room coming back 24 columns short after R (proved by removing the fix: 60 became 36).
   - `laws_check`, `interaction_check`: the laws with stand-ins that are no spell (`water_stand_in.gd`, `wind_stand_in.gd`, `shot_stand_in.gd`).
3. **Integration checks** (the older ones in `tests/checks`, run by `tools/run_checks.py`, which `test.py` calls): whole worlds, the AI, the network.
4. **Reference pictures** (`tools/look_compare.py`, scene `tests/looks/reference_shots.tscn`, references in `tests/reference/`): the waiting room, four spells at work, the tutorial and
   each biome, compared in 16 px blocks (animation and particles do not count; 2% of blocks changed fails; the tutorial 7% because it scatters props with dice of its own).
   A failure writes old, new and difference side by side to `reports/looks/`. After a change that is meant to alter how something looks, LOOK at the new pictures, then
   `python tools/look_compare.py --update`. Proved by drawing a red wash over the world: 10 of 13 differed (the rest were out of the wash's reach).

## Added later (2026-11-20, the second pass: "really make it comprehensive")

- **Static checks** (`tools/audio_check.py`, `tools/rules_check.py`, `tools/resource_check.py`, `tools/shots_check.py`: Python, no engine, about a second each; `test.py` runs them right after the unit tests and stops on a failure).
  `audio_check`: every owner/event in `data/sounds.json` and each spell's `sounds` has files; every file in `audio/` decodes, is not empty or silent, does not clip, has its `.import`;
  every level in `sound_levels.json` is for a real sound and does not push it over full scale (the rocks sound is tuned 2.6 dB over, told to the owner); nothing is orphaned.
  `resource_check`: every file a scene, theme or resource points at (and the project's theme) is held by git, and every picture, sound or font among them has its `.import` (a skin or font left out of a commit works here and breaks the build everywhere else).
  `rules_check`: `danger_at` wherever the `danger` group is joined; no `load()` in `_draw`; every `res://` path in a script exists; no spell-name branch in `scripts/spells/`; the laws
  (`elements.gd`, `damage.gd`, `substances.gd`) name no spell, school or spell class; American spelling outside quoted strings; every written-out `Sfx.cue("owner", "event")` is registered
  (an unregistered one plays nothing: the intro's swallowed page was silent for that reason). Add a rule here when the owner states one that a program can read.
  `duel_check` (integration): the Duel room is a screen wide, both are dealt a match's starting book, the AI waits then fights, the round is logged (to `user://duel_logs_check`, never the person's folder), a fall starts the next round with new books, and a badly wounded AI feels too weak to fight (`WizardBrain.WOUNDED_BELOW`).
  `shots_check`: every script that moves a body and hurts someone is in the group `shots` (and answers `hinder`, `pull`, `reflect`, `heading`, which the laws ask of a shot) or is named in `ALLOWED_MOVERS` with the reason it is not one. Lava balls, hail, boulders and Flaming Spheres each slipped past the wind this way and the owner found it; a new flying, falling or rolling thing now fails here until someone decides.
- **Text lint** (`tests/unit/text_lint_test.gd`): every spell description, chant line and state tooltip is held to the wording rules of CLAUDE.md section 0 (no figures, no team words,
  American spelling, no "for a while", no key names in the book, sentences, tooltips with no full stop and no advice). **States** (`tests/unit/states_test.gd`): every state has a name,
  tooltip and painted icon, and every state a spell or chant names exists.
- **`mob_sweep_check`**: every creature kind (the files in `data/mobs`) put through the laws as a wizard is (soak, ignite, oil, shock), slowed, rooted, shoved, pulled, frozen, struck by
  every school, fainted and killed (the dummy and turret must never fall); then every spell cast at a skeleton and at the giant. It found `EdgeArrows` crashing on a freed target and a
  Tide Surf polygon that cannot be filled.
- **`spellbook_check`**: every spell and chant page rendered in the real book; its writing ends above the page number, damage comes before cost, the cost is last, the NEW mark shows and goes.
  (A container is laid out only while it is visible: the check waits for the book to open once. The page's fixed height is the parent's, because the column grows to fit.)
- **`soak_check`**: random play (random spells at random places, random walking and jumping, the rivals playing) in each of the nine biomes (`MatchState.forced_biome`); fails on any
  error, a place or stamina that is not a number, a wizard that falls out of the world, nodes that pile up. Quick: three worlds for 12 s; `--full`: all nine for 40 s.
  Seeded (`-- seed=N`), so a failure comes again.
- **Engine `ERROR:` lines now fail a check** (`engine_errors` in `run_checks.py`; the shutdown noise, "resources still in use at exit" and the like, is ignored). They are not script errors
  and used to pass silently: this found a `get_meta(key, null)` in `Substances.live` (a null default is read by the engine as no default) and the pond's empty mesh. Never `get_meta(k, null)`.
- **Mutation testing** (`python tools/mutate.py FILE --count 20 [--with laws_check]`): breaks one comparison, sign or condition at a time and runs the tests; a SURVIVOR is a line nothing
  guards. Slow (a test run each); run it on the laws and the spell scripts now and then and write a test for what survives.
- **History**: every run of `test.py` appends each check's result to `reports/test_history.jsonl`; `python tools/flakes.py` lists checks that have both passed and failed, and checks that are
  getting slower.
- **`controls_check`**: the controls table of CLAUDE.md as a test: every action bound to the keys the table gives and no others, no two actions on one key (W is shared by design:
  jump and climb), and in the waiting room A/D walk and stop, W/Space jump, Tab opens and shuts the book, Enter opens the chant box, Esc closes it and pauses, M mutes. When the owner
  changes a key, change `BINDINGS` in the check and the table in CLAUDE.md together.
- **`saved_data_test`** (unit): the Library's record and the options file survive an empty file, half a file, text, JSON of the wrong shape, fields of the wrong kind, an older game's
  fewer fields, a huge history. It found that `GameSettings.load_saved` trusted the type of every saved value (now `_of_the_right_kind`).
- **More reference pictures**: the first menu, the Library, three spellbook pages (a spell, a curse, a chant) and the pause screen join the waiting room, spells, tutorial and biomes
  (`reference_shots.gd`); the wizard maker, two pages of the stats screen and the minimap joined them on 2026-11-20 (23 pictures). After changing how a screen looks, LOOK at the new picture, then `python tools/look_compare.py --update`.
- **Automation**: `.github/workflows/test.yml` runs the parse check, the unit tests and the static checks on every push (it needs `addons/gdUnit4` committed). `tools/hooks/pre-commit`
  runs the unit tests and static checks before a commit; it is switched on here (2026-11-20) with `git config core.hooksPath tools/hooks` (a fresh clone has to do it again; `git config --unset core.hooksPath` turns it off).
  `python tools/ci_rehearsal.py` does what GitHub's machines do (clone the last COMMIT, import, parse every script, unit tests, static checks) before a push, so a file only this machine has shows up first. Two failures it cannot show: a Linux-only difference (the first CI failures were `python -I` not seeing packages pip had put in a user folder), and the Windows export (no templates here); read those from the Actions run (`gh` is not installed: the run's log can be fetched with the API and the git credential).
- **Not built, and why:** a baseline of how well the AI plays (`tools/ai_bench.py`, `tools/ai_ladder.py` exist; they take minutes to hours and their numbers move with the dice, so
  a pass/fail line needs a chosen tolerance from the owner), and more network desync checks beyond `net_check`, `net_match_check` and the cluster checks.
- A picture of one spellbook page: `godot --path . --audio-driver Dummy tests/looks/book_page_look.tscn -- page=Barrier out=FILE`.
- **Tool notes:** in this environment the Bash tool eats backslashes in heredocs (regex written there came out wrong twice): write Python files with the Write tool.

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

## Older notes (still true)

## Network play (two copies of the game on this computer)

`tests/checks/net_check.tscn` (the shared waiting room) and `tests/checks/net_match_check.tscn` (a whole match) each run as two copies: start one
with `-- role=host` in the background, then one with `-- role=client`. Both must print PASS, and their logs must have no
`ERROR` lines. Run them in real time: no `--fixed-fps`. Drop `--headless` and add `out=DIR` for pictures of what each side sees.
See `11_network_play.md`.

## Showcase scenarios (`tests/looks/showcase.tscn`)

Run with `godot --path . tests/looks/showcase.tscn -- scenario=NAME out=DIR [only=Spell_Name]`.

| Scenario | What it shows |
|---|---|
| `world` | every enemy kind standing about, then the debug view |
| `kinds` | enemy art and colours |
| `spells` | every spell cast in turn among enemies, one screenshot each; `only=Fire_Breath` casts one spell with frames every 0.1 s |
| `ui` | portal arrow, portal, spellbook spreads (with a page turn), pause, game over |
| `wizard` | a dark-wizard duel |
| `brawl` | a mixed fight |
| `soak` | random casting among a few enemies, no screenshots; works headless |

**Notes:**
- Steps are sorted by time before they run, so you can add them in any order.
- Showcase runs pick a random map each time, so positions change between runs.
- Screenshots need a window: no `--headless` except for `soak`.

## Reading screenshots well

- **Contact sheets:** combine several into one image with PIL, crop and resize, and label each.
- **Crop where the action is.** Ground effects sit at y ≈ 550–650 on screen when the player is on the ground.
- **Check all three biomes** for anything that must read against dark, green and lavender backgrounds.
- **Never explain away something strange.** If something looks wrong (a white box, a floating piece, a gap), find
  out what it is:
  - run `only=Spell` for frame-by-frame screenshots;
  - temporarily print node positions;
  - hide groups of nodes and snap again;
  - write a tiny test scene.
  
  Remove any debug code afterwards.
- **Hitboxes:** run with `--debug-collisions` to see them.

## Finding a bug methodically (what worked)

1. **Reproduce it in the showcase,** with `only=` for spells.
2. **Isolate:** a minimal scene (a Node2D plus a Camera2D plus the thing). If it works in isolation but not in the
   game, list what differs: parent, lifetime, what else holds references, order.
3. **Instrument:** print the actual values (texture, material, modulate, filter) from inside the failing code.
4. **Fix the cause, not the symptom.** Then re-run the full minimum check above.

## Testing art and sound you can't fully judge

- **Art:** compare the new asset next to the characters in a screenshot, at game zoom. Pixel density and palette
  should match.
- **Sound:** profile it (`tools/audio_profile.py`) and say plainly that you couldn't listen.
- **Controls and feel:** say that you couldn't test by hand. The owner plays it and will report back.


## Writing a check that casts in a world

A wizard starts with no spells, so a test that casts in a world first calls the wizard's `ledger.learn_all()`. A test that needs a pit builds its floor high above
the ground (`sphere_check`). Known failures are listed in `16_open_work.md`.

## Picture tests (need a window; each takes `-- out=DIR`)

Besides those listed above: `look_check` (Smoke Screen, Ice Prison, Sinkhole, Stalagmite, Stone Wall and Eclipse at the moments that matter),
`pause_look` (the pause screen in every kind of world), `rock_art_look` (what `RockArt` makes; run with `-s`), `lab_lag_check` (every slow frame of the waiting room's
first seconds; `off=` switches things off to find the cause).


## The stats screen (end of a person's match)

`MatchStats` (`scripts/core/match_stats.gd`, all static) keeps the counts for the person at this machine: time survived, damage dealt and taken, kills, casts by spell, misses (a stroke that matched nothing, or a cast refused as too tired or too weak), accuracy, and a point for each chart every 2 seconds. `World` starts it with the match (`MatchState.stage == 0`), ticks it, and `_show_stats` puts a `StatsScreen` (`scripts/screens/stats_screen.gd`, drawn in code: an interface, so it may be) over the hud when the person falls, with where they placed. Damage is credited to a wizard through `SpellTargets.hurt(..., by)` or `MatchStats.strike(self)` before a direct blow; `arena.spawn_spell` tags what it spawns with the caster (`caster` meta) so that a spell's own hits can be credited. **Limits:** a blow on another person's wizard is counted here too (`Wizard.take_damage` on a likeness reports it before returning); the practice dummy is never a kill; damage past the last of a body's strength is not counted. Pointing at a chart shows the numbers at that moment. `tests/checks/stats_check.tscn` (add `-- out=DIR` for a picture, needs a window).

**The look of the stats screen (changed 2026-11-04):** it is a crystal ball seen close, not a dashboard. The owner said the first one (tiles, a grid of charts, a side panel) "reeks of LLM-generated design". `StatsScreen` draws the dark room and a stand, a `ColorRect` with `scripts/ui/crystal_ball.gdshader` is the ball (drifting mist in blocks of 4 px, so it sits with the pixel art), and a `Control` over it draws the writing and the chart of the page. The left and right arrow keys (or the arrows at its sides) turn through seven pages: the end, blows struck, spells learned, casting, the fallen, the tally and favourites; the pointer over a chart reads off a value. `tests/checks/stats_check.tscn -- out=DIR` takes `stats_0.png` to `stats_6.png`. The "Match stats" button is now a small crystal ball on its stand at the bottom left (`BallButton`, the same mist shader; node `StatsButton`). The library is a bookcase (`LibraryScreen`; art drawn by `tools/make_library_art.py` into `art/ui/library/`): books of no name, books leaning and lying in stacks, and nine named tomes (seven schools, the incantations and the Chronicle) whose names run down their spines. A tome opens as the spellbook does, found pages first and blank torn ones after, with ribbons for the world filter and counts in the margins. The Chronicle's first page holds the figures (matches played and won, pages known, title, and from the matches kept: time played, kills, best placing); after it comes a page for each match played to its end, newest first, with how it ended, the date, the worlds, a line of damage dealt and taken, and the counts. The ribbons keep only the matches that went through a world. `MatchStats.summary` builds the record when the person falls or wins (`World._record_match`), `Library.record_match_end` keeps it in `history` of the library file (about half a kilobyte each, newest 5000 kept, so the file stays under about 2.5 MB; a cloud version would keep them in a database instead), and the Chronicle's text is for the human at the machine, so it may name numbers and labels. The F1 panel has Win game (every other wizard falls) and Lose game (the person falls), which end the match for real (`tests/checks/debug_end_check.tscn -- mode=win|lose`).

**Eruption stress test (`tests/tools/eruption_perf.tscn`, needs a window):** every volcano erupting over and over, the ash storm raining fire all the time, and all four wizards with every page together. `-- seed=5 seconds=60 [near=1] [calm=1]` prints frame rates and, twice, the per-frame cost of each kind of node. It found that every check for fire (`SpellTargets.fire_points`, asked by mud, thorns, plants, wizards and more, many times a frame) rebuilt a list with a point for each column of every lava pool, and each point cost a scan of the pool's grid: the cost grew with the lava, wherever the player was looking. A lava pool now keeps its heat points until its liquid changes (`Pond.heat_points`), and the list is kept for the frame.

**Eight wizards (`WorldGraph.PLAYERS`, read by `World.WIZARDS` and `Net.SEATS`):** the worlds are wider (`MatchState.STAGES`: 900, 560, 340 and 240 columns (owner, 2026-11-23: shrunk more, to force fights; the earlier sizes were 900, 660, 480 and 360), the last world closes in (`ClosingWalls`); the castle's share is 0.6), `SurfaceGen._starts` spreads the starts evenly over the free ground (never in a volcano's cone; three spots to a castle), and `Net.rival_palette` gives the brains beyond the fourth figure another set of colours. Checks that set a wizard down at the player's start and send a spell across the ground depend on what lies there: with the starts moved, `group_a_check` and `blizzard_freeze_check` use seed 3 (flat to the east), `raise_dead_check` lays a slab to walk to, and `ridge_check` picks a crest that no other ridge hides. `brains_start_check` skips a wizard that was beaten on the way.

## Lessons from the eight-wizard work (2026-11-06)
- A check that waits for a timer is slow to fail: give every wait its own short limit and print what it waited for (`net_match_check` took 20 minutes to fail, and about a minute to pass once the real cause was found: the winner's stats screen holds the ending until someone puts it away, and no one is there).
- With eight wizards, a world full of AI wizards roams and casts at whatever a check is testing: put the others away (`set_physics_process(false)` and move them to (-9000, -9000)), as `route_check` and `net_spells_check` now do.
- `net_hazard_check` needs a seed whose first world is a graveyard: seed 2 (the order of biomes follows the seed: `MatchState.biome_of(0)`; seed 1 became a portal world).
- A check must fail without the fix: `net_hazard_check` (a crypt guard struck on the host must fall on the client) and `canopy_check` were each run once without their fix to see them fail.
- `net_spells_check` still fails now and then under the load of the whole set (a stamina split measured on the client); it passes alone.

## Every check, and how to run it

```
GODOT="/c/Users/Jordan Polun/Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe"
"$GODOT" --headless --path . --import                          # after adding or changing any asset
"$GODOT" --headless --path . --quit-after 200                  # parse check: grep the output for "SCRIPT ERROR"
"$GODOT" --headless -s tests/checks/test_gestures.gd                  # must print "784 of 784" (or more, if you add checks)
"$GODOT" --headless -s tests/checks/test_pages.gd                     # the pages each wizard is dealt and a ledger's rules
"$GODOT" --headless --path . tests/checks/intro_check.tscn            # the cut-scene (add `-- mode=skip`, or `-- out=DIR` for pictures, without --headless)
"$GODOT" --headless --path . tests/checks/scripts_load_check.tscn     # every script of the game and the tests loads (the start-up reaches only some)
"$GODOT" --headless --path . tests/checks/sound_ownership_check.tscn    # every sound has one owner, a file, and no two owners share one (docs/handoff/05_audio.md)
"$GODOT" --headless --path . --fixed-fps 60 tests/checks/sound_cues_check.tscn    # footsteps, landings and surf are heard only when they happen
"$GODOT" --headless --path . tests/checks/flow_check.tscn             # lab, portal, cut-scene, loading, world
"$GODOT" --headless -s tests/checks/test_nav.gd -- seeds=6            # the wizards' map of the ways agrees with the generator's
"$GODOT" --headless -s tests/checks/test_stages.gd -- seeds=6         # the smaller worlds a match collapses into: walkable, spread starts, every page placed
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/collapse_check.tscn  # a whole match through its collapses (time shortened)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/gate_check.tscn -- seed=8 only=ice  # a wizard clears gates with spells (without only= it walks to them: minutes)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/interaction_check.tscn  # spells that meet: water puts out fire, fire dries mud, lightning lights plants and shocks pools, a tornado over fire
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/follow_check.tscn -- seed=0  # piranhas, ice and a Geyser follow a pool's liquid as it flows
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/geyser_check.tscn  # a Geyser's and a Tide Surf's water is real liquid, not made over and over
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/wall_liquid_check.tscn  # a Stone Wall holds back poured lava like any ground, and the lava runs on when it is gone
"$GODOT" --path . tests/looks/minimap_look.tscn -- seed=0 out=DIR  # how much of the minimap is ground (needs a window)
"$GODOT" --path . tests/looks/water_look.tscn -- out=DIR             # pictures of a Geyser and a Tide Surf by the waiting-room pond (needs a window)
"$GODOT" --path . tests/looks/frostbolt_look.tscn -- out=DIR         # a Frostbolt in flight and bursting on a dummy far off (needs a window)
"$GODOT" --path . tests/looks/surf_pond_look.tscn -- out=DIR         # a Tide Surf across the waiting room's pond: a run of frames, and what the wave reads of the water and the ground (needs a window)
"$GODOT" --path . tests/looks/pools_look.tscn -- out=DIR             # Oil Slick and Mudslide on uneven ground (under a floating slab, on top of it, across its edge, at the pond's slope): they stay on the ground they were cast on (needs a window)
"$GODOT" --path . tests/looks/tour_look.tscn -- out=DIR stops=20    # a walk along a whole open world, a picture at columns spread across it and at its highest and lowest ground; WORLD_SEED=4 is the snowy peaks (needs a window)
"$GODOT" --path . tests/looks/bonfire_look.tscn -- out=DIR [seed=N]  # a picture of a Bonfire beside the wizard in the waiting room, or in the world of a seed (needs a window)
"$GODOT" --path . tests/looks/marks_look.tscn -- out=DIR             # pictures of the Hex, Fight or Flight and Moonbeam marks (needs a window)
"$GODOT" --path . tests/checks/minimap_check.tscn  # the minimap stays in the top right corner as the window is resized
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/ocean_world_check.tscn  # the sea over the world in lengths, wrecks with air pockets, driftwood and kelp, a wizard out of its depth swims and loses breath
"$GODOT" --path . tests/checks/lab_lag_check.tscn [-- wait=S off=Class|autoload:Name|draw]  # every slow frame of the first seconds of the waiting room, with what was switched off (needs a window)
"$GODOT" --headless -s tools/bake_wand_cursor.gd  # remakes art/ui/wand_turns.png, every turn of the wand cursor, after the wand or its code changes
"$GODOT" --path . tests/looks/ocean_look.tscn -- out=DIR  # pictures of the ocean from the player's own view: the raft, the surface over a wreck, the wrecks on the floor (needs a window)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/sky_world_check.tscn  # everyone flies and drifts down, pages rise and come round from below, clouds rise, thunderclouds sting and strike, spells that need ground are refused
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/eruption_check.tscn -- seed=5  # an ashlands volcano erupts: a smoke plume, lava over the rim that cools and goes (add `out=DIR` for pictures, needs a window)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/stalagmite_check.tscn  # a Stalagmite rises from the ground under the tip of a drawn peak (add `-- out=DIR` for a picture, needs a window)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/sinkhole_biomes_check.tscn -- seeds=0,1,2,4,5,9,13  # a drawn U digs a pit of its shape in every kind of ground, the castle's slab floors too (add `out=DIR` for pictures, needs a window)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/ridge_check.tscn -- seed=4  # the snowy peaks' ridges: a wizard lands on one and S drops them through it (add `out=DIR` for pictures, needs a window)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/tutorial_path_check.tscn  # the tutorial room is shut off place from place: the book starts empty and a page at each place gives its spell, the dummy and the skeleton (put down by a Faint) kill whoever passes them awake, turrets kill the unprotected, a cliff needs the double jump chant, thorns kill until burnt, a pit cannot be jumped
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/tutorial_ai_check.tscn -- seconds=1100 speed=4  # a general AI wizard plays the whole tutorial from an empty book to the exit with no deaths (slow, full set only; speed= runs physics faster)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/gauntlet_check.tscn  # the gauntlet room itself: pages, the other wizard, the book, where the fallen restart
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/gauntlet_sense_check.tscn  # an obstacle is known only once seen (a room as a world), a gate that is gone is seen to be, nothing is dropped on one's own head, a throw past a ledge is pictured right, a wide pit with its far side off the screen is crossed
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/gauntlet_ai_check.tscn -- seconds=1200  # by hand: an AI wizard runs the gauntlet and the run is recorded (chapter 23, section 20)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/tutorial_check.tscn  # the tutorial room's page at each place, and the library's counts (add `-- out=DIR` for pictures, needs a window)
"$GODOT" --headless --fixed-fps 60 --path . tests/tools/match_stats.tscn -- seed=3  # one whole match of AI wizards at real times: the pacing of each world, how often wizards are near each other, and whether the winner won by pages or by casting (takes minutes; run several seeds and compare the RESULT lines)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/sinkhole_check.tscn  # a Sinkhole lowers the ground under it and leaves the ground beside it (add `-- out=DIR` for a picture, needs a window)
"$GODOT" --headless -s tests/checks/test_liquid.gd                      # the flowing liquid on its own: falls, levels, fills a pit, keeps its liquid, is quick
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/liquid_world_check.tscn -- seed=3  # a world's pools and a pit dug beside one (seeds 3, 5, 7, 12 have pools)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/dark_check.tscn  # a wizard walks across a stretch of spike strips
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/spectate_check.tscn  # the player falls and watches a rival (add `-- collapse` to follow into the next world)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/pull_check.tscn  # the portal tears open at the top and sucks the wizards in (add `-- out=DIR` for pictures, needs a window)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/spark_check.tscn  # Spark Strike lands on the ground under open sky
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/stairs_check.tscn  # a swinging stair is a one-way platform: a wizard stands on it and holding S drops them through
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/stairwell_check.tscn  # the castle has thirteen swinging stairs (`SwingStair`) in three stairwells, each swinging among landings on other floors; a wizard waits for one, crosses it and is carried (add `-- out=DIR` for pictures, needs a window)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/menu_check.tscn  # the first screen is the open spellbook: a sign drawn with the left button held chooses its inscription, and the page turns (add `-- out=DIR` for pictures, needs a window)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/settings_check.tscn  # the Settings page (`SettingsPanel`, kept by `GameSettings` in `user://options.cfg`): a cog sign on the first screen and a button on the pause screen open it; choices are kept, shake and cut-scenes obey them (add `-- out=DIR` for a picture, needs a window)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/lab_revive_check.tscn  # whoever dies in the waiting room is on their feet at once
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/dither_check.tscn  # a brain standing still does not turn round every frame (the roof and range wishes)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/level_wall_check.tscn  # the wall of nine crystals sets the AI level; the sparring partner sleeps unless the player is in its section
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/likeness_check.tscn  # the wizard maker: its words open it, and the page with them comes up before the magic mirror floating over the slab of the waiting room, a figure and colours chosen are worn and kept (`GameSettings` look and palette, `Net.look_of`/`palette_of`/`rival_look`), the four figures are one height (`WizardLook.SCALE`), a brain never wears a person's figure (add `-- out=DIR` for pictures, needs a window)
"$GODOT" --path . tests/looks/look_palettes.tscn -- out=DIR  # every figure in every set of colours, side by side (needs a window)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/cluster_check.tscn  # each wizard starts with no spells and finds a cluster of pages by their spawn (`Pages.cluster_of`), in every biome
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/brains_start_check.tscn  # the AI wizards read their cluster
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/blizzard_freeze_check.tscn  # a Blizzard chills and then freezes whoever stays in it (add `-- out=DIR` for pictures, needs a window)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/group_a_check.tscn  # Barbs, Pebble, Hailstorm and Featherfall
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/group_b_check.tscn  # Thorn Whip and Insect Plague
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/group_d_check.tscn  # Eldritch Blast, Hemorrhage, Supernova and Scythe, each cast in a world against a dummy
"$GODOT" --path . tests/looks/attacks_look.tscn -- out=DIR  # pictures of those four (needs a window)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/group_c_check.tscn  # Thunderclap (throws everyone near back but the caster, and dazes them) and Rocket Jump (the caster is thrown far up)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/leech_check.tscn  # the tether, the split of a spell's cost and what breaks it
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/raise_dead_check.tscn  # a skeleton with a master: never touches them, fights a rival and a rival's skeleton, follows, falls with its master
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/mirage_check.tscn  # a false page that fades when anyone comes near, and a brain that learns
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/sphere_check.tscn  # the Flaming Sphere rolls, climbs a wall, falls into a pit and climbs out, burns, goes out (add `-- out=DIR`, needs a window)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/eye_check.tscn  # the Chant of the Scrying Eye: a window bottom right, the eye over the watched wizard, the ground made round them (add `-- out=DIR`, needs a window)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/castle_spells_check.tscn  # the castle takes spells: a boulder rests on a swinging stair, a Stalagmite and a Sinkhole work on an upper floor
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/avalanche_check.tscn  # the peaks' avalanche rumbles, then runs down its slope and hurts whoever it runs over, once
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/pieces_check.tscn  # small pieces: a world's four words and its seed, the spell table and its buttons, and the colour of every school
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/ritual_check.tscn  # the chants: how accurately they must be said, and what each gives
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/library_screen_check.tscn  # the library's ledger, its face-down cards and its world filters, from a file of its own
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/castle_sinkhole_fall_check.tscn  # a wizard dropped into a castle pit sinks into it and stays, or falls through to the floor below
"$GODOT" --path . tests/looks/castle_sinkhole_look.tscn -- out=DIR  # pictures of a Sinkhole dug in every kind of castle floor (needs a window)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/biome_jump_check.tscn  # the F1 panel goes to a world of any biome, whatever the seed deals
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/parity_check.tscn  # Push, Geyser, Tornado, Tide Surf and a shot do the same to a person's wizard and the brain's
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/brain_spells_check.tscn  # the brain knows every spell: each is given alone to an AI wizard in the place it wants it, and cast (add `-- only=Hex,Sneak` for some)
"$GODOT" --path . tests/checks/eclipse_check.tscn  # an Eclipse darkens the screen of the one inside it (add `-- out=DIR` for pictures)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/knight_check.tscn  # a castle knight stands at its post until a wizard comes near, fights them, and walks back
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/sentinel_check.tscn  # a sentinel shoots a rival wizard in range, not one out of range
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/cross_check.tscn -- seed=4 kind=flood spells=Frost%Bridge  # a wizard crosses a gate with a spell (kind=chasm, flood, piranhas, sentinel, wall or gas; spells=chant:deep_breath for a chant; no spells= and it stays put)
"$GODOT" --headless --fixed-fps 60 --path . tests/checks/route_check.tscn -- seed=3 moves=500  # every kind of move works in real physics (`trace=X,Y,TX,TY` follows one)
"$GODOT" --headless --fixed-fps 60 --path . tests/tools/arena_sim.tscn -- seed=7 seconds=300 report=60  # AI wizards alone in a world: pages read, who is beaten, where they were held up
"$GODOT" --path . tests/looks/showcase.tscn -- scenario=spells out=C:/some/dir          # a screenshot of every spell
"$GODOT" --path . tests/looks/showcase.tscn -- scenario=spells only=Fire_Breath out=DIR # one spell, frame by frame
"$GODOT" --headless --path . tests/looks/showcase.tscn -- scenario=soak out=DIR  # random play; look for errors
"$GODOT" --headless --path . tests/checks/net_check.tscn -- role=host &  then  ... -- role=client  # two copies in a shared waiting room (no --fixed-fps!)
"$GODOT" --headless --path . tests/checks/net_match_check.tscn -- role=host &  then  ... -- role=client  # two copies play a whole match (add `leave` to both)
"$GODOT" --headless --path . tests/checks/dedicated_check.tscn  # starts a dedicated server (`-- --server`, see tools/run_server.bat) as a program of its own, joins it, plays into a world and leaves (no --fixed-fps). Add `--upnp` to the server (not in the test) to open its port on the home router and print the address to join at
```

- **All the checks at once:** `python tools/run_checks.py` runs the quick set (56 checks, about 55 seconds on six cores) and prints one line for each, ok or FAILED. `--full` adds the slow ones (108 checks, about 5 minutes): a whole generated world, the showcase's scenarios, longer route checks and the network checks, which start two or three copies of the game. A scene check also fails when it prints a `SCRIPT ERROR`. How it stays fast and steady: long checks are split into shards (`test_nav#1`, `brain_spells_check#2`...); the longest start first (times are kept in `times.json` in the output folder); the network checks run first, all together, each on a port of its own (`WIZARD_PORT`, read by `Net.port()`), with nothing else running, because they run in real time and give up when starved; the rest run below normal priority; a Godot crash while starting is started again and one while closing, after passes were printed, is not a failure; and a check that fails is run once more (a pass then is listed as FLAKY, and the first try is kept as `check_<name>_first_try.txt`). `-j N` sets how many run at once (default cores + 1); names on the end pick checks (`python tools/run_checks.py --full ritual`). A flaky check is a bug in the check or the game, not something to retry past: the ones found so far were a freed page tested with `is` in the brain (`_goal_lost`), a rival with every spell freezing the person in `raise_dead_check`, other wizards putting water in the ground `geyser_check` counted, and a route move that ended on a great tree's ledge. `brain_spells_check dice=N` rolls the dice differently to look for a roll that fails.
- **Coverage:** `python tools/run_checks.py --all --cov` runs the scene checks in a scratch copy of the game with `gd-tools` (see `tools/coverage_run.py` for the setup) counting the lines that ran, and prints the scripts that ran least. It takes ten minutes or more. `gd-tools` cannot read about twenty of the scripts (it names them), so they are left out of the figure; a check run with `-s` has no autoloads, so the gesture, page, navigation and stage checks are not counted either.
- **Other scenarios:** `world`, `kinds`, `ui` (portal, spellbook pages, pause, game over), `wizard` (a duel), `brawl`, and the other scenarios named at the top of `tests/looks/showcase.gd`.

- `tests/checks/ai_drills_check.gd` (`--full`): situation drills for the AI. Each builds one small scene in the waiting room (a rival drawing a boulder over the partner, standing at a ledge, frozen, behind a Barrier) and asks the partner's brain what it would do, with the idea on and with it off (`AI_OFF=read,terrain,shatter,shield,kit,brace,rocket,water,window,burn,landing,habit,stone,ambush,decoy,reserve,recover,thicket,range_memory,caution`, `BrainProfile.off`). It reads the brain's choice, not its legs, so it is quick and steady. Add a drill here for every new sensible thing the AI is taught: `-- name` runs one. The room's `hold_partner` keeps the partner where a drill puts it.


## The character creator (2026-11-17)
`parts_check` (every layer, every option, pixel match with the art's reference sheet, look strings, all 58 animations, memory) and `pose_check` (the state of the body -> the animation, the magic layer
keeping to the body, the gem's color) are in the quick set. Pictures: `tests/looks/parts_look.tscn -- out=DIR scenario=lineup|anims|magic|memory`. `brain_spells_check` shards 1 and 3 failed in the same
spells (Push, Tornado, Spore Puff) with the creator switched off too, while the working tree held another session's unfinished brain edits: not caused by it, but not shown to pass either.

`laws_check` and `interaction_check` prove the laws of the world (handoff 03, "The world has laws") with stand-ins that are no spell: a source of water, a wind and a shot. `laws_check` also proves that a creature is soaked, lit, oiled and shocked by the same rules as a wizard. A new interaction gets a case like these.

- `punch_check`: the P key: 1 damage in reach and in front, none out of reach or behind, 0.25 s cooldown, no safety window started.
- `hit_source_check`: per-source hit windows: one cast cannot hit a wizard twice inside `HURT_GRACE`, another cast can, a hit with no source uses the shared window.
- `heal_check` (`tests/checks/heal_check.tscn`): the heals (`Mending`): each chant and spell does what its page says; every heal over time shares one allowance; one at a time; a hit ends a Breathe and wakes a sleeper; moving ends a Rest; Stitch pays per blow landed; Recovery, Gamble, Long Rest; a second chance turns away any death, once, and brings the wizard back where they last stood safely; Cauterize does nothing on a wet wizard; the Healing Spring mends and wets whoever stands in it, rivals too, and a wizard has one.

## Dice (2026-11-25)

All chance comes from the world's seed through `Dice` (CLAUDE.md, rule 15). A test that wants one certain run, or another run in the same world, calls `Dice.reset(number)` before it begins (not `seed()`). `tests/tools/ai_arena`
run twice with the same `seed=` and `--fixed-fps` is the same match to the last line of its log (40 s and two of 120 s, eight wizards); `dice=N` is another match in the same world (`tools/still_share.py` uses it).

