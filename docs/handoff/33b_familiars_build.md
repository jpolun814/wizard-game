# 33b. Building familiars (handoff, 2026-12-13)

> **Record (2026-12-13):** familiars and bells are now in the game (`scripts/wizard/familiar.gd`, `scripts/terrain/familiar_bell.gd`). Trust the code where this handoff differs.

The design and the owner's decisions are in `33_familiars.md`. Read all of it first. **Don't start until the owner has played spell levels and asks for this.**

Written for a small model. Follow the steps in order. When something isn't covered here, stop and ask the owner one clear question. Don't guess. File and line references were true on 2026-12-13; check them.

## 0. Rules for this whole job

- **Read first:** `AGENTS.md`, `02_codebase_map.md`, `11_network_play.md`, `29_authoritative_server.md`, `28_server_bot_audit.md`.
- **Never commit, push or delete** the owner's files unless asked.
- **After each step:** the test suite (removed 2026-12-18). At the end, the full the test suite (removed 2026-12-18). Report what's red and why. Don't loosen a test or add a wait.
- **After adding a `class_name` or art:** `"$GODOT" --headless --path . --import`, then `--quit-after 200` and grep for `SCRIPT ERROR`.
- **Randomness:** only through `Dice` (read the top of `scripts/core/dice.gd`).
- **Player-facing words:** "Press Tab to bond" is confirmed. Any other new line is a draft: show the owner.
- **The AI:** standing order 1 applies to step 8.

## 1. The ledger holds the familiar

**File:** `scripts/core/ledger.gd`

1. Add `const FAMILIAR_LEVELS := 3` and `var familiar := ""` (a school id: "Fire", "Water", "Air", "Earth", "Flora", "Shadow", "Blood", or "" for none).
2. Add `func set_familiar(school: String) -> void`: sets it and does `version += 1` (the AI's caches watch `version`).
3. In `level(page)`: keep the unknown case (0). For a known page that is a spell of the familiar's school, return the level it returns today plus `FAMILIAR_LEVELS`. A `test_levels` value (F1 panel) is returned as it is, with nothing added. Chants get nothing.
4. `copies(page)` does **not** change, so a fallen wizard never spills familiar levels as pages.
5. Change no call site of `ledger.level`: casting, the spawner, the brain, the spellbook and the pickup text all get the total from this.
6. `MatchState.ledgers` already carries ledgers to the next world, so the familiar comes along. Check that a new match starts with none.
7. **Every place that builds, copies or sends a ledger must carry `familiar`**, as `32b_levels_build.md` step 4.4 required for copy counts: `Ledger.of`, starting ledgers, anything that serializes a ledger, the late joiner's catch-up, the dedicated server's state and the `book` record. The list of bonds made in this world is not enough: a bond from world 1 must reach a machine that joins in world 2. Add a net test for exactly that.

**Done when:** `tests/unit/ledger_familiar_test.gd` (removed 2026-12-18) passes: +3 only for known spells of the school; unknown stays 0; chants unchanged; `copies` unchanged; `version` bumps; the waiting-room ledger (`everything`) gives 4; setting "" removes it.

## 2. Pages decided at pickup

**Files:** `scripts/core/pages.gd`, `scripts/terrain/page_pickup.gd`, `scripts/arena/world_pages.gd`, `scripts/arena/arena.gd`.

Keep `Pages.allotment` and `Pages.plan` as they are: they still decide where pages lie and what each world holds. What changes is that a laid spot no longer says which page it is.

0. **Old tests (the suite went 2026-12-18).** First `grep -rn "\.page\b\|schools()\|sight_facts\|cluster_of\|starting_deal" code/` and list the callers. Update them to the new rule.

1. **Sealed spots.** `PagePickup` gets `var sealed := ""`, one of: "" (fixed, as today), "open", "locked", "copy", "stack", "start".
   - From `plan`'s layout: a unique page in a locked room is "locked", any other unique page "open", a single copy "copy", a stack "stack".
   - A starting pile (`_lay_clusters`) is "start".
   - A fallen wizard's pile (`lay_spoils`) stays fixed.
   - The tutorial, waiting room and lab lay fixed pages, as today.
1b. **What a sealed pickup holds before it is read:** `page = ""`, empty `spoils`, and `var count` (1; 3 for a stack; for a start pile, 4 plus the light page if dark, plus the chants). So:
   - `gives(ledger)` is true unless `ledger.everything`. Without this, Tab does nothing (`WizardHand.read_underfoot` and `_ask_to_read` both ask it).
   - `pages_here()` and `new_pages()` return nothing until the draw.
   - In `Arena._page_read`, for a sealed pickup, `coming` (and so `PageFlight`), and what is learned all come from the `pages` argument, on every machine, not from the node.
   - In `brain_goals.gd` (~line 347) and `sky_goals.gd` (~line 36), empty `schools()` means "chant" today. The sealed case must be handled **before** that branch.

2. **The bags**, kept by the host in `WorldPages`:
   - open: the names of the world's "open" unique pages; locked: those of its "locked" ones;
   - start: for each kind (attack, move, defense, heal), the pages of that kind that `Pages.starting_deal` gave the eight seats, plus the extra light pages it added.
3. **Drawing.** `func draw(pickup: PagePickup, ledger: Ledger) -> Array[String]`, on the host:
   - "open" / "locked": one page from that bag, removed from it.
   - "copy": one of every drawn spell the world can use (`SpellData.spells` minus `Pages.unusable_in(biome)`), put back.
   - "stack": one such spell, three times.
   - "start": one of each kind from the start bags, removed, plus the chants every wizard starts with, as `deal` gives them. If the world is in `Pages.DARK_START` and none of the four is in `Pages.LIGHT_MAKERS`, add one light page from the extras (if none is left, any of `LIGHT_MAKERS` usable there).
4. **The familiar's lean.** `const FAMILIAR_ODDS := 0.4` (0.25 until 2026-12-23). When the reader has a familiar, split the candidates into its school's and the rest. With chance `FAMILIAR_ODDS` draw from its school's, otherwise from the rest. If one side is empty, draw from the other. (Don't draw it *on top of* an ordinary draw: that gives more than the odds.) For "start", split within each kind.
5. **Dice:** `Dice.at(world).of([...])` keyed by the match seed, the world's stage and the pickup's name, so the same read gives the same page.
6. **Reading.** In `Arena.read_page`, when the pickup is sealed, draw first, then pass the names as `carried`. `_page_read` already carries names to every machine. Make `PagePickup.take` use the carried names, not the pickup's own `page`/`spoils`.
7. **Plain look.** A sealed pickup uses one parchment color (`#f2e2b0`) for outline, light, sparks and fan cards. Today these come from the spell's school (`_ready`, `_fan_out`). `_chime` must not ask `ledger.knows(page)` for a sealed one (always chime). `schools()` returns an empty list.
8. **Mirage** (`scripts/spells/mirage.gd`) must look exactly like a sealed page, or it gives itself away.
9. `drop` and the F1 tools: check each for code that reads `pickup.page` on a sealed pickup.

**Done when:** `tests/unit/page_draw_test.gd` (removed 2026-12-18) passes: same seed, same draws; no unique page comes out twice; locked spots only give locked pages; a start pile is one of each kind and no two piles share an attack, move, defense or heal; dark starts have a light; with a familiar, a coin roll just under `FAMILIAR_ODDS` draws from the school's side and one just over draws from the rest (pass the roll in, so no seed can fail this; if you also count many draws, make the band 5 standard deviations wide and say why); nothing unusable in the biome is drawn. A net test (follow the existing ones) reads a sealed page on one machine and checks both ledgers match.

## 3. The familiar's body

**New:** `scripts/wizard/familiar.gd` (`class_name Familiar`, a `CharacterBody2D`), one made per wizard whose ledger has a familiar.

- `collision_layer` 0, `collision_mask` terrain only. Group `"familiars"`, so it is not a spell target and nothing can hit or push it. It is **not** in `"danger"` and **not** in `"fires"` (so water can't put the salamander out). The three that give light **do** join `"lights"`, as Glowcap does, so Eclipse veils them (the world's laws).
- It reads its wizard each physics frame; it is not sent over the network (each machine moves its own).
- **Walkers** (salamander, undine, gnome, mandrake, black dog): head for a spot 40 px behind the wizard at up to `Wizard.SPEED`, with gravity, stepping up rises of one tile (32 px), never jumping. They don't walk off into water, lava or a drop. The undine also walks on water (not lava).
- **Floaters** (sylph, corpse candle, and everyone in the sky world): hover 34 px above the wizard's feet, 40 px behind, easing toward it. They pass through terrain.
- **Teleport:** when farther than 430 px (half a screen: 1280 / 1.5 / 2), move to the solid spot behind the wizard. If there is none (wizard in the air, over liquid, on a vine), wait until there is. Call `reset_physics_interpolation()`.
- **Effect:** make one helper, `Fx.step_swirl(parent, from, to, color, size)`, out of `_shadow_step`'s lines in `scripts/spells/caster_spells.gd` (the two `Fx.pop` and two `Fx.burst`), and use it in both places. Shadow Step must look as before. For familiars: out pop size 40, in pop size 16, bursts of 10 at speed 90, color `SpellData.SCHOOL_COLORS[school]`. Sound: the `dark_whoosh` file, registered as a familiar cue (`tests/static/sound_cues_registered.py` (removed 2026-12-18)).
- **Picture:** `AnimatedSprite2D` from the strip, 10 frames a second moving, 5 standing, flipped to face the way it goes.
- **Light** (salamander, sylph, corpse candle): a `PointLight2D`, `Fx.soft("light_01")`, `texture_scale = 220.0 / Fx.TEX_SIZE`, colors (1.0, 0.51, 0.12), (0.75, 0.84, 1.0), (0.86, 0.12, 0.2). Check `Eyes._lights_now` picks it up, so the AI sees by it too. Set the energy by eye in an underground world and show the owner.
- **Hidden:** it is seen exactly when its wizard is (`WizardStatus.is_seen_by` / `is_faded`): fade it and switch its light off with them.
- **Decoy** (`scripts/spells/decoy.gd`): when its caster has a familiar, make a copy that follows the decoy.
- **Death:** the body goes; the bell appears (step 4). **Wild Shape, Golem, Fight or Flight:** nothing changes.

**Done when:** `tests/scene/familiar_follow_test.gd` (removed 2026-12-18) passes: it follows; it doesn't jump when the wizard does; past 430 px it teleports; over a gap it waits; a floater never teleports for a jump; a spell that hurts everything in a circle doesn't touch it; a faded wizard's familiar is faded.

## 4. Bells

**New:** `scripts/terrain/familiar_bell.gd` (`class_name FamiliarBell`, group `"bells"`), with `var school`.

- Picture: `art/familiars/bell_<school>.png`. It bobs, glows, sheds motes and is outlined in its school's color as a school page does, but more gently (33_familiars.md). Move that code from `PagePickup._ready` into one shared helper first.
- Reach: the same as a page (`PagePickup.touches`: the drawn box meets the body's hitbox). Under it: "Press Tab to bond". For the school the wizard already has, no words show and Tab does nothing.
- **Tab** (`WizardHand.read_underfoot`): a page underfoot first; otherwise a bell.
- **Host decides**, as for pages: an ask-to-bond RPC like `_ask_to_read`, then `_bonded` on every machine, and a list of done bonds for late machines (`_bonds_done`). The bonder's ledger gets `set_familiar`, the bell goes, and if they had a familiar its bell is laid on the floor at that spot.
- **In a world:** after the unique pages and **before the copies**, lay 8 bells (copies already run out of spots and get dropped; a copy must be dropped rather than a bell, in castles' `CASTLE_SPOTS` too): one of each school and one more picked by the world's dice. Place them as copies are placed (`Pages._lay_copies`: halls and open ground, as far from everything as can be), never within 3 tiles of a page or another bell. Sky world: they drift like `FallingPage`.
- **Fallen wizard** (`WorldPages.drop`): if they had a familiar, lay its bell at least 3 tiles to one side of the pile, on floor a wizard can walk to (see `_cluster_spots`); in the sky, hang it apart. Then `set_familiar("")`.
- **Waiting room and lab:** seven bells in a row, endless (bonding doesn't use one up, and no old bell is left).

**Done when:** `tests/scene/familiar_bottle_test.gd` (removed 2026-12-18) passes: 8 bells with every school; none within 3 tiles of a page; bonding sets the ledger; swapping leaves the old bell; a death leaves pile and bell in separate reach; Tab with both in reach reads the page. A net test bonds on a client and checks host and client agree, and a late joiner too.

## 5. Spellbook and text

The level arrow (`spellbook.gd` `_level_mark`) and the pickup text already use `ledger.level`, so they show the total. Check the book refreshes when the familiar changes (`spellbook.refresh()` on bond and death). No new words.

**Done when:** a scene test shows the arrow at 4 on a one-copy spell of the familiar's school, and no arrow on another school's.

## 6. Waiting room, lab, F1

Covered by step 4. Add to the F1 panel (`scripts/ui/debug_panel.gd`): set a familiar for yourself or the AI wizards. Hidden while `Net.online()`.

## 7. Tutorial: the corpse candle

**File:** `scripts/arena/tutorial.gd`. It teaches through the world: no popups, no new words.

- After veil Row B, lay a Necromancy bell, then **Row C: 7 turrets**, built and spaced exactly as rows A and B (6 columns apart, so bolts are more than 0.5 s apart).
- The counts: after Row B the player has Crimson Veil at level 4, which stops 5. With the candle it is level 7, which stops 8. Seven bolts pass only with the candle. Recheck these against `Wizard.VEIL_BLOWS` and the spell's `levels`.
- Seven bolts take about 4.5 s to run through: check that Crimson Veil lasts long enough for that, not only that it stops enough blows.
- Later columns and `STARTS` move along; follow how the veil rows were inserted.
- A wizard who falls there keeps the familiar and stands up at the row's start.

**Done when:** a scripted tutorial test: without the candle Row C kills; with it the wizard gets through.

## 8. The AI (standing order 1)

Read the last section of `17_redesign_plan.md` and sections 27 and 27a of `23_movement_planning.md`, and say which step of the plan this is. If none fits, stop and ask. No new weight, wait or threshold.

- **What could come out of a sealed page** is public: `Pages.every()` minus `Pages.unusable_in(biome)` (for a copy or stack, spells only). The brain uses that set with the `FAMILIAR_ODDS` lean of its own familiar, never the host's bags (doc 28).
- **Sealed pages:** `sight_facts()` of a sealed pickup (and of a Mirage) says only that it is sealed, and how many it holds. The brain never reads the bags. Its value is the average, over that set, of what `_take_page`'s scoring gives a new spell or a level (`brain_goals.gd` ~line 340, `sky_goals.gd` ~line 36), weighted by the draw rules for its own familiar.
- **Bonding** is one more thing it can go and do, scored in the same picture as a page: the value of +3 levels on its known spells of that school, minus what it gives up if it swaps.
- **Rivals:** it may read a familiar it can see, and judge that rival's spells of that school 3 levels up. It never reads a rival's ledger.
- A bell it has seen is remembered like a page (`Sighting`).

**Done when:** `python tools/ai_trial.py` runs; a test shows a brain walking to the bell of its strongest school and leaving a worse one; the report says how often AI wizards bonded.

## 9. Recording and finish

- `MatchRecorder`: add `familiar` events (bond, swap, drop: wizard, school, place) and the familiar in the `book` record. Record the drawn name in each `page` event. Update the record list at the top of the file.
- `tools/loop_measures.py`: add the share of casts in the familiar's school, and the top spell's share with and without a familiar.
- Bonding chime: pick two free soft chimes (NOX SOUND Essentials, CC0, first), and **the owner chooses**. Never make a sound.
- Update `02_codebase_map.md`, `art/CREDITS.md` (sound), and `AGENTS.md`'s table.
- Screenshots with a window (`--audio-driver Dummy`): each familiar in a graveyard and underground.
- Report: what was built, the choices listed at the end of `33_familiars.md`, and what you couldn't check (sound, feel).

**The whole plan is done when:** every step's test passes, the full suite passes, and a two-machine game and an AI match have been run with familiars.
