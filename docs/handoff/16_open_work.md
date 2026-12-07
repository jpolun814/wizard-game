# 16. Open work

What the owner has asked for or decided that is not built yet, and what is known to be wrong. Everything finished has been taken out of this list; the history
is in git. Any player-facing line follows section 0 of `CLAUDE.md`, and no new spell is built without the owner approving the idea first.

## Measuring the AI

The old step-by-step testing plan was out of date after the 2026-11-30 brain rewrite and is archived. To measure a change use `tools/ai_trial.py` (read its header) and `25_ai_decisions.md`.

## AI movement: what is left (2026-11-27)

The plan of `23_movement_planning.md` is built (sections 15 and 16). Left:

1. A few things are still chosen by name in the brain: chants (which to say, and when), the ways over gates and chasms, standing under a roof, and the spam test opponent. `brain_names_test` holds the count of quoted spell names (83); it may only fall.
1a. Attacks, self-help spells and the answers to a shot or a rival too close are valued from what they do (chapter 23, sections 17 and 18). The figures about bodies and fights at the top of `AttackValue` and `HelpValue` are judgments not yet tuned against matches. Great Oak is not weighed (it harms nobody until something knocks it down). Falls do no damage, yet the AI still shoves rivals off ledges: the owner is to say whether it should.
2. Seen in the measurements: castle stands at stairs, a wizard held by a mob without answering.
3. With Rocket Jump, a cornered wizard has usually spent it already on the old get-away reflex, and comes down where it may not want to.

## Waiting on the owner

- **More attacking spells** (about 60% of spells able to do damage was the aim): on hold. Propose ideas as `CLAUDE.md` section 6 says; build only what the owner picks.

## Bugs and known failures

- **`test_world` (full set):** on seeds 7, 15 and 23 the rooms next to the start of a 1200-wide world with halls cannot be reached. It fails the same way at the start of
  2026-11-12, before that day's work; not looked into.
- **`tutorial_ai_check` (a long run by hand, in neither set):** the AI wizard now finishes the tutorial in 4 of 5 seeds, 362 to 380 s (chapter 23, section 19). Open: the brick wall in seed 2; the giant, the second pit and the one-blow stretch put it back in most runs; it does not learn from being put back; it is handed the whole room's layout.
- **`brain_spells_check`, by the dice** (2026-11-16): a brain's dice are now drawn from the global ones (`WizardBrain`: `rng.seed = randi()`), so `-- dice=N` brings a failure back
  exactly. Hunter's Mark (the rival was put over a gap and fell out of the world) and Mirage (the real page it needs was out of its sight) failed because of the scenes, and are fixed.
  Not fixed: Push (about half the dice), Tornado and Spore Puff (now and then) never get up to the rival's ledge, or never cast, in the 60 seconds. The wizard is in fight
  mode (`BrainCombat.footwork`) and runs at the rival under the ledge without leaping or lifting; the "page" in its status is only its last journey, not the cause. The run
  that `python tools/run_checks.py` makes is `dice=0`, which fails all three: try `-- only=Push dice=0`.
- **Quit to desktop freezes the window (found 2026-12-05, not fixed; older than the Stage 1 work):** in a real window (not `--headless`), quitting from a world or the waiting room freezes the game when it has run for about 10 seconds or more (5 seconds is fine; the main menu always quits). A bare `get_tree().quit()` freezes the same way, so it is not the pause menu's button. A clean copy of HEAD f23a2c00 freezes too. The frozen process is idle, not spinning: its main thread is blocked inside `D3D12Core.dll` (stack read with a thread sampler; no symbols), and `project.godot` sets `rendering_device/driver.windows="d3d12"`. Not the liquid pool task (`WIZARD_SEED` runs it inline: still froze), not the log writers, not an autoload. Forcing `--rendering-driver vulkan` froze as well, so D3D12 is a suspect, not proven. Next: set the driver to vulkan in Project Settings and play a minute, then quit.
- **Intermittent:** `net_spells_check`'s "the one on the tether pays the other half" under full-set load.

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

- **Spells leave the gem of the weapon** (`WizardShow.tip(w)`, `WizardShow.launch_tip(w)`, found in each weapon's magic-layer art, so every weapon is handled alike; `tests/looks/gems_look.tscn` marks the gem on all 15). Shots are clipped behind the gem as they leave (`Projectile.emerge_from`, `emerge.gdshader`); placed spells are traced from it (`StaffTracer`). A shot ignores its caster for its first 0.3 s (`Projectile.CLEAR_CHECK_AFTER`).
- **Pixel art made by rig scripts** in `tools/wizard_parts/`: `water.py` (`WaterPixels`: the Water Jet, Geyser and Tide Surf), `feathers.py` (Featherfall), `cracks.py` (Stone Wall), `status_icons.py`. Still drawn in code: the Stone Wall's outline box, the pond's surface (a liquid grid), textured terrain polygons, interface.
- **Decoy's gesture is the stick figure** (the Golem's, on the Umbramancy buttons); the figure of eight is unused. The Hex star, Fight or Flight mark and so on show only on creatures: a wizard has status bubbles.

## Sounds (2026-11-19)

- **`spark` has lost its electric snap** (it is thunder alone now, since the synthesized crack was taken out); listen to it, and if it is flat find a CC0 recording of a crackle.
- **Unverified by ear:** all the NOX sounds (the four voices, the footsteps for each ground, the camp fire, the waterfall for the Water Jet and the Geyser, the drone for Raise Dead, the cloth for pages) were chosen by analysis; the quiet ones (`cast_fire`, `fire_hit`, `gravity`, `summon`) were raised by ear-less guess.

