# 16. Open work

> **2026-12-14: open bugs and failing tests now live in GitHub issues** (`jpolun814/wizard-game`, issues #1 to #25; standing order 7 in `AGENTS.md`). Search them with `gh issue list`. The detail below is the old copy, kept until each entry is replaced by its issue number; when they differ, the issue is the one that is kept up to date.

What the owner has asked for or decided that is not built yet, and what is known to be wrong. Everything finished has been taken out of this list; the history
is in git. Any player-facing line follows section 0 of `AGENTS.md`, and no new spell is built without the owner approving the idea first.

## Measuring the AI

The old step-by-step testing plan was out of date after the 2026-11-30 brain rewrite and is archived. To measure a change use `tools/ai_trial.py` (read its header) and `25_ai_decisions.md`.

## AI movement: what is left (2026-11-27)

The plan of `23_movement_planning.md` is built (sections 15 and 16). Left:

1. A few things are still chosen by name in the brain: chants (which to say, and when), the ways over gates and chasms, standing under a roof, and the spam test opponent. `brain_names_test` holds the count of quoted spell names (83); it may only fall.
1a. Attacks, self-help spells and the answers to a shot or a rival too close are valued from what they do (chapter 23, sections 17 and 18). The figures about bodies and fights at the top of `AttackValue` and `HelpValue` are judgments not yet tuned against matches. Falls do no damage, yet the AI still shoves rivals off ledges: the owner is to say whether it should.
2. Seen in the measurements: castle stands at stairs, a wizard held by a mob without answering.
3. With Rocket Jump, a cornered wizard has usually spent it already on the old get-away reflex, and comes down where it may not want to.

## Waiting on the owner

- **More attacking spells** (about 60% of spells able to do damage was the aim): on hold. Propose ideas as `AGENTS.md` section 6 says; build only what the owner picks.

## Bugs and known failures

- **`test_world` (full set):** on seeds 7, 15 and 23 the rooms next to the start of a 1200-wide world with halls cannot be reached. It fails the same way at the start of
  2026-11-12, before that day's work; not looked into.
- **`tutorial_ai_check` (a long run by hand, in neither set):** the AI wizard now finishes the tutorial in 4 of 5 seeds, 362 to 380 s (chapter 23, section 19). Open: the brick wall in seed 2; the giant, the second pit and the one-blow stretch put it back in most runs; it does not learn from being put back; it is handed the whole room's layout.
- **AI ledge failures (Push, Tornado, Spore Puff)** went with `brain_spells_check`: issue #7 (closed); the test suite was removed 2026-12-18.
- **Quit to desktop freezes the window (found 2026-12-05; issue #10, closed 2026-12-14: the owner does not think it still happens):** in a real window (not `--headless`), quitting from a world or the waiting room freezes the game when it has run for about 10 seconds or more (5 seconds is fine; the main menu always quits). A bare `get_tree().quit()` freezes the same way, so it is not the pause menu's button. A clean copy of HEAD f23a2c00 freezes too. The frozen process is idle, not spinning: its main thread is blocked inside `D3D12Core.dll` (stack read with a thread sampler; no symbols), and `project.godot` sets `rendering_device/driver.windows="d3d12"`. Not the log writers, not an autoload. Forcing `--rendering-driver vulkan` froze as well, so D3D12 is a suspect, not proven. Next: set the driver to vulkan in Project Settings and play a minute, then quit.

## Easing in new players (settings, not modes)

The owner prefers settings to easy and hard modes. Built: Rival skill (Easy, Normal, Hard) on the Settings page. The owner (2026-11-16) turned down the ideas
proposed so far (a smaller wizard count, a list of the spells held with their shapes, and the like): ask before building any aid.

## Competitive play and ranks (owner, 2026-11-06)

- **Custom and competitive matches,** as in Rocket League: a custom match lets every setting be changed; a competitive one uses one fixed set (eight wizards, standard
  rival skill, no aids, standard regeneration and collapse), the same for everyone, and only it counts toward rank. It needs a choice on the first screen and in the
  host's lobby, the settings sent to every machine, and `Library` recording the match type.
- **Ranks:** a tier only, from the Wizard101 levels (Novice, Master, Grandmaster and so on; confirm the list with the owner). There is no favored school (owner, 2026-11-16: "just
  grandmaster, not grandmaster pyromancer"). The rating rises on a good result and falls on a bad one (an Elo summed over every pair of wizards by finishing place, or a Glicko or
  TrueSkill style rating, so new players move fast at first); the tier, not the number, is shown; AI wizards wear made-up titles for show and never touch the rating. Clients are
  trusted, so a rating is only fair among friends: say so, build no anti-cheat. Order: the custom and competitive split first, then the rating and tier.

## The server (owner, 2026-11-06)

- **Decided:** no Steam for now. Friends off the home network will join a dedicated server on a cloud machine (AWS) by address, which the game already does.
- **Built:** a dedicated server with trusted clients (`-- --server`, `tools/run_server.bat` and `tools/run_client.bat`; `11_network_play.md`).
- **Not tried:** the "Windows Dedicated Server" export preset (`export_presets.cfg`, `build/WizardServer.exe`): this computer has no export templates. When it is
  exported, run it with `--headless -- --server`, and make whatever needs art or sound to exist cope (the `Warmup` autoload loads pictures and sounds at start-up).
  A Linux preset for AWS comes after.
- **The big step:** the server as referee, running the one true simulation while clients send only their inputs. It touches every spell, the AI and the liquids, so it
  goes in parts (damage, deaths, page reading and the result first). Ranks only count once this is done.

## Left open by the combo and momentum work (2026-11-18)

- **(Fixed 2026-11-20: `brain_spells_check` and `ai_drills_check` pass; the real faults were a missing Golem stroke in `BrainHand._beside_itself_stroke`, so the brain chose Golem and drew nothing, and checks whose set-up did not suit the spell. Push lifts about 150 px, so its check uses a 100 px ledge.) The AI does not know the new air control.** In the air the keys only nudge (`Wizard.AIR_STEER`). `brain_spells_check` now fails on navigation (the brain wanders, "explore", and never reaches the ledge or the spot), and `ai_drills_check` was already failing. Rework the brain's jumping to commit to a direction before leaving the ground.
- **Status bubbles on other machines** show only what the marks carry (frozen, slowed, veiled, wet, burning, oiled); the rest (hexed, bleeding, breath, rage...) show only on the machine that drives the wizard. Send start and duration if the owner wants them all.
- **Book lines for Water Jet and Oil Slick are drafts** and need the owner's confirmation. Spell costs (20, 24), Water Jet push (`WaterJet.PUSH`), the shock multiplier (`Coating.SHOCK` 1.6) and the burn numbers are first guesses to tune.
- **Mute and Blind** are dead states (nothing sets them): remove if the owner agrees.
- **`Eyes.lights_near`** raises a freed-instance error (`scripts/brain/eyes.gd:133`).

## Where spells come from, and what was drawn in code (2026-11-18)

- **Spells leave the gem of the weapon** (`WizardStance.tip(w)`, `WizardStance.launch_tip(w)`, found in each weapon's magic-layer art, so every weapon is handled alike). Shots are clipped behind the gem as they leave (`Projectile.emerge_from`, `emerge.gdshader`); placed spells are traced from it (`StaffTracer`). A shot ignores its caster for its first 0.3 s (`Projectile.CLEAR_CHECK_AFTER`).
- **Pixel art made by rig scripts** in `tools/wizard_parts/`: `water.py` (`WaterPixels`: the Water Jet, Geyser and Tide Surf), `feathers.py` (Featherfall), `cracks.py` (Stone Wall), `status_icons.py`. Still drawn in code: the Stone Wall's outline box, the pond's surface (a liquid grid), textured terrain polygons, interface.
- **Decoy's gesture is the stick figure** (the Golem's, on the Umbramancy buttons); the figure of eight is unused. The Hex star, Fight or Flight mark and so on show only on creatures: a wizard has status bubbles.

## Sounds (2026-11-19)

- **`spark` has lost its electric snap** (it is thunder alone now, since the synthesized crack was taken out); listen to it, and if it is flat find a CC0 recording of a crackle.
- **Unverified by ear:** all the NOX sounds (the four voices, the footsteps for each ground, the camp fire, the waterfall for the Water Jet and the Geyser, the drone for Raise Dead, the cloth for pages) were chosen by analysis; the quiet ones (`cast_fire`, `fire_hit`, `gravity`, `summon`) were raised by ear-less guess.


## The AI and rivals' levels (2026-12-13, from 32b step 10)

- **The brain does not model rivals' levels.** It judges a rival's spells at level 1 and never reads a rival's ledger (`AttackModel.harm_to`'s default). Learning rivals' levels from what it sees (copies picked up in view, spells cast at a higher strength) is later work.
- **`AttackModel.states_worth` still reads base `strikes`** for the states a spell puts on, so a level's longer hold is not yet in the brain's picture for the brain's own casts (the damage part is level-aware).

## Level work: open at the end of 2026-12-13
- Body physics differs by 0.0015 px at a slope landing (issue #4, open).
- The movement replay on seed 3 (a pond's slow and sink a tick early on the copy): issue #3, closed 2026-12-16.
- The network sweep on seed 3 (three early checks fail in a full run, pass alone): issue #6, closed.
- The AI's own-cast reads now use each spell's level: can-cast check, hand price, gate price, planner costs, and since 2026-12-23 (#203) heals and other spells for itself, the reach its feet count on, Shadow Step's carry and the price of a planned cast. Rivals are still read at level 1 (`brain_threat.gd`, `brain_belief.gd`), by design (the owner's rule for rivals' levels is not built).
- Spore Puff's cone is grown inside its own effect script (`spore_puff.gd`); the brain reads only pellets and spread for Barbs, which has no level for them.
- Rivals' levels are not shown on screen (the pickup line spawns over the person's own wizard only) and the brain reads a rival at level 1, as step 10.4 of 32b says (honest default, per 28_server_bot_audit.md).

## Spell levels: status at the owner's close (2026-12-13)

- **Levels are built and the owner accepted them** after a full game ("the levels are good"). Charging is not built (32 section 12).
- **Open, duplicate Ignite fireballs (owner-reported, still seen 2026-12-13).** Standing still in a multiplayer waiting room, one Ignite cast shows two Fireballs. The owner's game log (`net_2026-12-13T21-39-48_w1`) records two Fireball spawns per Ignite cast, about 0.1 s apart at the same spot, both removed at the muzzle. The cast record count is one per stroke. `scripts/arena/cast_spawn.gd` (`_take_predicted`, `_make`) is unchanged from HEAD, so the matching code predates the level work. The old `cast_check` passed all variants, so it did not cover the standing-still case. Next step: a standing-still cast check with a temporary print in `_make`/`_take_predicted`.
- **Charging: planned, not built (2026-12-18).** The owner's answers are in `32c_charging_build.md` (status: ready once the owner says to build; its section 4 overrides section 4 of `32_charging_and_levels.md`). Issue #86 is the open charging issue.
- **Open, mouse on page at high levels.** No test yet that each drawn spell's mouse and level mark stay on the page at level 2 and level 10. Bathe's status row is now one full-width row above the foot lines (owner chose one row).
- **Open, `loop_measures` (32 step 11).** It reads only `match_` files; the owner's game logs are `net_` files, so it has not been run on a real match.
- **Left red by the owner:** `scene/movement_replay_test` on seed 3 (pond timing); `resources_exist` until the level art is committed.
