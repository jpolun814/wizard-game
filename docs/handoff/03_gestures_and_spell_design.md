# Gestures and spell design

## How a stroke becomes a spell

1. **Recording:** the player holds one or more mouse buttons. Every button pressed during the stroke is added to
   `_active_mask`, so Left then Middle counts as Earth. Points are recorded relative to where the press began.
2. **On release** (`Caster._end`):
   - **Too short:** a stroke shorter than `MIN_STROKE_LENGTH` (20 px) is ignored.
   - **Recognizer:** the $1 recognizer scores the stroke against **only the templates bound to that button
     combination** (`StrokeReader.templates_for`). This restriction is why a Stonefall can't come out as a Tornado.
   - **Shape detectors** then run for shapes $1 handles badly (all in `StrokeShapes`, asked by `StrokeReader._detect` and claimed in `_read_shapes`): `inward_spiral`, `ring_then_line_split` (Push),
     `snowfall_line`, `cloud_line` (also Frost Bridge's wave), `pit_stroke`, `cone`,
     `icicle_triangles`, `rising_wave` (Smoke Screen), `stem_and_arc` (a stroke that sets off upward and curls: Liana,
     Geyser and Spore Puff, told apart by proportions in `stem_gesture`), `swell` (Tide Surf, Leech and Thorn Whip: a long rise to a curling crest), `coil`
     (Tornado), `sawtooth` (Bramble), `w_shape` (Flytrap) and `pad_line` (Lily Pads). Flare, Decoy, Eclipse and Hex are
     $1 templates (a flame, a figure of eight, a crescent, a pentagram, a geyser peak). A detector match claims the reading (`StrokeReading.claim`: score 1.0) and fills `info`.
   - **Straight strokes:** a flick that is near-vertical becomes `wall` (Firewall). A flick starting on solid
     ground with Earth held becomes `stone_wall`.
   - **Thresholds:** a score below `tolerance` (0.70) is a misfire, which costs
     stamina and plays a fizzle. A recognized shape with no spell on those buttons is also a misfire.
3. **`cast_resolved`** goes to the arena, which deducts the cost (`SpellData.cost_for`, scaled by drawn size)
   and spawns the effect.

## Rules for a good gesture

1. **It pictures the effect.** It's the silhouette of the thing (mountain, cloud, cone, pit, box, crack) or its
   motion (an inward spiral pulls in, a zigzag down is lightning).
2. **The drawing places it.** Where and how big you draw is where and how big it happens, wherever that makes
   sense: Snowfall along its line, Ice Prison in its box, Push's circle as the area, Icicles under their ceiling. Size should cost stamina (`cost_for`).
3. **Distinct within its button combination.** Two spells on the same buttons must not be confusable when drawn
   sloppily. Spells on different buttons may share a shape: Ignite, Frostbolt and Blink are all flicks, which
   is good, because muscle memory carries across schools.
4. **Drawable by a mouse in about half a second.** One stroke only, never more than about 3 turns.
   Direction-independent where possible (mirrored and either way round).
5. **Readable from an AI wizard's drawing.** The player learns shapes by watching the other wizards draw them.
6. **Shown in the spellbook.** `preview_points` must produce a stroke that the caster itself recognizes, which
   the test enforces.

## Adding a gesture, step by step

1. **Spell entry:** add a `Spell` resource to `res://data/spells/` (right-click, New Resource, Spell; or copy a `.tres`):
   school, gesture name, targeting, cost, draw, effect and a short damage line. Put the effect script's path in `effect_path`
   if it is placed as one effect (see `Arena._new_effect`). If what it sends starts at the staff's gem or the mouth and not the
   middle of the body, say which in `leaves` (the answers: `SpellCast.start_of`); the recipe takes its start from `SpellCast.start()`.
2. **Template or detector:**
   - **$1 template** (for an outline-like shape): add to `recognizer_templates()`, plus an alias if several
     templates mean one gesture.
   - **Detector** (for a structural shape): write `my_shape(points) -> Dictionary` as a static function in `gesture/stroke_shapes.gd`. Ask it in `StrokeReader._detect` only
     when `options.has("my_shape")`, and claim it in `_read_shapes` at the place where it must rule others out, with what `info` needs.
   - Robust detectors measure structure, not exact geometry. Count turns, check straightness with
     `StrokeMeasure.max_deviation`, compare arm lengths, check whether the stroke closes (start near end), and use total
     turning angle measured over spans of a few pixels (2 px steps are noisy).
3. **Preview:** add `preview_points("my_shape")`, plus `preview_ground` if it must start on the ground.
4. **Routing:** a simple effect needs nothing (its resource names the script). A spell that needs more gets a recipe in one of the four tables (`CasterSpells`, `AimedSpells`, `PlacedSpells`, `ShapeSpells`, in `scripts/spells/`) and lists itself in that table's `recipes`.
5. **Tests:** add the gesture to the mirrored list in `tests/checks/test_gestures.gd` (removed 2026-12-18) if direction shouldn't matter,
   plus any special checks. The rotated-cone checks are an example.
6. **Drawing on the move:** run `godot --headless --path . -s ai_tools/measure_drift.gd` (about half an hour with `-- hands=0`; without it each attack is also drawn by eight wandering hands, as the AI's is in a fight, which takes hours for the whole table and has so far been done for Eagle (#115), Pebble, Ignite, Frostbolt and Shadow Step (#285), the most cast first; the other attacks are still without hands, so their figures are too kind: a flick takes 15 to 23 minutes; `only=Push,Eagle` measures those alone and keeps the other rows) and keep the whole table it writes to `data/ai/stroke_drift.json`: a new gesture changes other spells' figures too. It measures the stroke as the hand draws it (`BrainShapes.drawn`, which the hand builds its strokes from: size, both ways round where mirrored, a sided stroke's leftward figures under `leftward`, and an aimed one's at every 45 degrees under `aims`), so a changed `drawn` size needs it too. `misread` lists the ways, in degrees, that an aimed stroke is taken for something else or nothing, and the AI does not aim it there, nor between such an angle and the next it was drawn at (#283, #430; `angles` measures only that). Each way is drawn a hair to each side of it, so one lying right on a reading's edge (20 degrees off upright is a wall's) counts as misread: there the reading falls either way with where the wizard stands. A spell with no row, or a row for another size, fails the spell audit.
   **How often a hand draws it:** also run `godot --headless --path . -s tools/measure_read.gd` and keep `data/ai/stroke_read.json` (about 40 minutes; a new or changed gesture changes other spells' figures too, so run the whole of it). `tests/unit/test_brain_reads.gd` fails until it is run.
7. **Dark wizard:** in the spell's data, `strikes` (used against someone) or `helps` (cast for oneself), and `drawn` if its shape is put somewhere (all explained over the fields in `Spell`). No code in `BrainHand`, using preview points
   placed and scaled in the world.
8. **Run** `tests/checks/test_gestures.gd` (removed 2026-12-18). Every check must pass.

## Testing pitfalls already found

- **Shaky strokes:** shaky tests use slow sinusoidal wobble plus pixel noise. Thresholds tuned on perfect strokes
  fail on real hands.
- **Preview too small:** a preview drawn too small (a short Push tail, a shallow crack zig) fails at 0.7x size.
  Make previews bold.
- **Template collisions:** a $1 template from another school can steal a match if templates aren't restricted
  to the held buttons. That is why they are restricted.
- **Partial detection:** the caster's templates load in `_ready`, so tests must run in `_process` (first frame),
  not `_initialize`.

---

# Designing spells the owner will like

## The test every spell must pass

| Question | Bad answer | Good answer |
|---|---|---|
| What real thing is it? | "a magic ring of fire" | "a flamethrower", "a boulder dropped from above" |
| How is it countered? | "it can't be" | "get behind a wall", "jump", "Barrier", "watch the warning" |
| What does its gesture picture? | "a circle, because" | "the funnel of a tornado, wide at the top" |
| Does physics apply? | goes through platforms, ignores walls | stopped by ground, stone, ice and platforms like the real thing |
| Who does it hurt? | only foes, magically | anything it physically touches, the caster included (except the caster's own projectile right as it leaves) |
| Does it fit its school? | Earth spell made of light | Earth is stone, sand, ground and weight |

## School identities

Six schools, each cast with its own mouse buttons (see `SpellData.SCHOOL_BUTTONS`). A shape may repeat in two schools only
where it makes sense for both, and two spells on one button combination never share a shape.

- **Fire** (Left, orange `#ff6a2a`): burning, heat, lightning from the sky, light and smoke. Spark is Fire but stays
  lightning-yellow (`SpellData.SPELL_COLORS`).
- **Water** (Right, cyan `#7fd8ff`): slowing, freezing, solid ice you can stand on, dousing, floods. Control rather than
  burst damage. Ice is part of Water.
- **Air** (Middle, pale silver `#d8e4ee`): pushing, deflecting, shields, wind. Little or no damage. Push is the only spell that
  lifts the wizard.
- **Earth** (Left + Right, brown `#b8864a`): stone, ground, sand, weight. Slow, heavy, terrain-shaping.
- **Flora** (Left + Middle, green `#6fcf6a`): plants. They grow, hold and trap, and every one of them burns. Not called
  Nature, so lightning is not confusingly "not nature".
- **Shadow** (Right + Middle, purple `#7a5aa0`): sight, decoys, curses and gravity. No wizard has a school of its own:
  everyone casts from the same pool.

## Interactions worth building (owner-approved direction: physical consistency)

- **Fire and ice:** Fire melts icicles and Blizzard snow; Frost puts out fire patches.
- **Lightning and stone:** lightning hits a Stone Wall instead of whoever is behind it.
- **Push and hazards:** pushing an enemy into Mudslide or fire makes those hazards a combo.
- **Wind and fire:** Tornado carries fire patches, becoming a fire whirl.
- **Force and ice:** a frozen enemy shatters with Force or Earth. This already exists; keep the pattern.
- **Built (`tests/checks/interaction_check.tscn` (removed 2026-12-18)):** cold and water put fire out (`SpellTargets.douse`: a Frostbolt's shatter, a Geyser, Blizzard snow put out a Firewall, burning ground or a Bonfire; each has a `quench`); fire bakes a Mudslide dry; Spark sets plants alight and, landing in a pool, shocks whoever stands in it clear of the bolt; a Tornado that meets a fire becomes a fire whirl (`Tornado.ablaze`). A new fire joins the `"fires"` group, gets a `quench` if water should stop it, and says where it burns with `fire_profile` (see `FireQueries.fire_points`); it burns only where it says, so a fire not yet lit says only what is.

## Spells added later (gestures chosen with the owner)

- **Vacuum** (Air, lungs: an infinity sign on its side, `Lungs.smother`): the air is drawn out of one wizard's lungs. It breaks when the caster casts again or is hurt.
- **Updraft** (Air, arrow up): a lasting column; any number; lifts by adding to `velocity.y`.
- **Silence** (Shadow, slashed circle): a ring in which `Wizard.silenced()` is true, so the player's caster is disabled, a brain will not start a cast and chants are refused (`is_muted`).
- **Fight or Flight** (Blood, question mark): by a coin flip (the cast's own seeded dice) the target either fights (`rage_time`: the game casts random known spells for them through `Wizard.ensure_caster`, and their own casts are blocked) or flees (`fear_time`, `afraid_of`: cannot walk toward the caster).
- **Sinkhole** (Earth, a U; the pit is as wide as the U, between 50 and 130 px to a side): `RockWorld.dig` changes the outline the rock is cut from and cuts the world again. Permanent. Works on any ground: a world's rock (a castle floor is a slab, and the pit goes through it to the floor below), and the waiting room's ground, which is a line of heights every `Terrain.EDGE_STEP` (8) pixels so that a pit keeps the shape that was drawn. `tests/checks/sinkhole_biomes_check.tscn` (removed 2026-12-18) digs one in every biome. `Sinkhole.fit` lays the drawn line onto the world: a U drawn down into the ground is as deep at each place as the line sinks below the surface there, and one drawn in the open air is let down so its top rests on the ground (its height is the depth; never deeper than a jump clears). The AI does not know about pits: a wizard may walk into one.
- **Sneak** (Shadow, wave): the wizard shows at a third of their strength for a while (`Wizard.fade_time`, mark `FADED`, so other machines see it). Nothing is coded for the dark: a faint sprite is simply hard to see there.
- **Hunter's Mark** (Blood, arrow): `HuntersMark` keeps an edge arrow (group `"hunts"`) on the nearest other wizard for a while; only the caster's machine shows it.
- None of these five is known to the AI wizards yet (`WizardBrain` has no score or stroke for them).

## The spell pool

Every spell, its shape, its counter and its gate tags are in `docs/spell_pool.md`. Design
each new spell with the checklist in `AGENTS.md` §6, and expect the owner to veto physics they find unfair.

## Rituals (typed)

- **Said once, kept for the match:** Land, Insight, the Second Leap and Swift Feet (`Ledger.LASTING`, `Ledger.settle`): the gift stays through every world once the chant works. The others (Bonfire, Boundless Vigour, Rift, Deep Breath, Mark, Return) are cast again each time.
- **Chanting needs breath:** nobody can chant while `Lungs.holding()` (under water, in the Chant of the Deep Breath, or `smothered` by Vacuum). New ways to hold the breath set that, and need no check of their own. While held without the chant, the air (`breath`) runs down and then the wizard suffocates.
- **Scrying** (`Scrying`, `EdgeArrows` group `"scryings"`): the chant fixes an arrow at the screen edge on the nearest page the speaker has not read; it goes when that page is read, and chanting again looks for another.
- **Existing:** the `RITUALS` table in `scripts/arena/ritual_input.gd` holds them: Land (minimap), Insight (enemy info), Bonfire (a healing fire), Boundless Vigour (endless stamina), Second Leap, Rift, Swift Feet, Deep Breath, Mark and Return, and Darkvision (`melius in tenebris video`: the light of a flare with no flame, `Flare.unseen`; said again in each world, and the brain says it in the dark, `BrainMend`).
- **Chants are Latin-ish and grammatical-sounding.** Longer chants are for stronger effects.
- **Accuracy sets power.** Stopping partway does nothing; garbling backfires.
- **Text:** the spellbook shows each ritual's name, chant and one short line. Never repeat "costs no stamina".
- **Unbuilt ideas from the original vision:** Words of Unmaking (clear hazards), Scrying (preview the next
  wave), Ward of True Sight (cure blind), Summoning of the Bound Servant.


## Detectors read before the recognizer

Read before the recognizer's guess, in `Caster` (each only on the buttons whose spells use that gesture): `hailstorm` (a ring, a line out, a line down), `feather` (three sweeps across, each bent down in the middle and ending lower than it began, like a falling feather's path), `sphere` (a ring drawn from the bottom, then a level line: the ring-then-line reading with a level tail), `hand` (five peaks, one after another, returning along a base) and `portrait` (a closed box
taller than it is wide, with four corners; a leaning box is turned upright first). Near misses (four or six fingers, a box on its side, an oval, an open box, a straight zigzag, two sweeps, sweeps bent upward) are in
`tests/checks/test_gestures.gd` (removed 2026-12-18).

## The world has laws; spells only make things (owner, 2026-11-20: "that's the point")

**The principle.** The game has laws of physics, not a table of spell-against-spell cases. A spell says what it MAKES (water, heat, cold, moving air, a hard blow, oil); things in the world have PROPERTIES (wet, burning, oiled, frozen, a shot, a cloud, a fire); a few laws, each written once, act on the properties and never ask where they came from. Water puts out fire from a pond, a jet, a geyser, a snowstorm or a splash of ice, and any fire, a flare included. Oil makes a fire burn longer on a wizard, a skeleton or a goblin, from a slick or from anything else. A new spell that makes water must work with every existing interaction without anyone touching an interaction file, and a new interaction must work for every spell that makes the thing. **Never write `if node is Fireball`, `if spell == "Ice Prison"` or `if school == "Fire"` in an interaction.** The AI's spell scoring (`scripts/brain`) and `Casting`'s "can this spell be cast here" checks are not interactions and may name spells.

**How a thing takes part** (the groups and methods; each law is in the file named):

| Law | Who makes it | Source says | Receiver says |
|---|---|---|---|
| Water puts out fire (`Elements`, `scripts/spells/elements.gd`, a node in every arena) | anything that is water: join group `"waters"`, answer `wets(point)` and `washes(flame: Touching)` (does its drawn or standing water meet this shape); snow also answers `soaks() -> false` | a pond, jet, geyser, snow, wave; a single moment (ice shattering, an eruption) calls `Elements.splash(tree, at, radius)` | a fire joins `"fires"` and answers `quench()` (a shot is just ended), `flame_shape() -> Pieces` (its flames as drawn; without it the collision shape serves, as for a shot) and `flame_points()` (rain, and whoever looks for fire); a burning plant is one too |
| Water soaks any body that it touches | the same sources | | any body with `wet_time` (below) |
| Water washes away oil (`Elements`) | the same sources | | an oil slick (`lies_at()`, `wash_away()`) |
| Moving air thins clouds and puts out flares (`Elements._blow`) | join group `"winds"`, answer `blows_at(point)` (Gust, Tornado, Push) | | a cloud joins `"clouds"` and answers `dissipate()`, `span()`; a flare is in `"flares"` |
| A Barrier turns a shot away (`Elements.shield_turns`) | | any shot (group `"shots"`) that meets a wizard with a Barrier | the shot answers `reflect(heading)` or `deflected()` |
| What a fire is to everything that cares about fire (plants, oil, ice, pads) | a fire answers `fire_profile()`: where, how hot, how big, shot or not | `SpellTargets.fire_points` | |
| What a kind of blow does (`Damage`, `scripts/spells/damage.gd`) | a blow has a kind: heat, cold, force, lightning, piercing, dark, blood. A school gives its blows a kind in one table (`Damage.OF_SCHOOL`); a bolt of lightning joins group `"lightning"` | | heat ignites, lightning strikes the wet harder, force shatters the frozen, for ANY body (`SpellTargets.under_the_laws`: every blow of a spell goes through it once, whether `hurt` lands it or a shot does, and there Adrenaline strengthens it) |
| What clings to a body (`Substances`, `scripts/spells/substances.gd`) | whatever makes water, flame or oil calls `Substances.soak/ignite/oil(body)` | | EVERY body (wizard and creature) has `wet_time`, `burning_time`, `oiled_time`, `is_wet()` ...; a wet body cannot be lit, water puts a burn out, oil doubles a burn, a burn bites (`burn_bite`), a creature of an element is proof against its heat (`immune_to`) |
| Fire melts ice, burns plants and lily pads, lights oil | nothing special: they ask `SpellTargets.fire_touching` | | |

**Rules for new work:**
1. A thing that is water, fire, wind or a blow joins the group and answers the method in the table. It does not look for the thing it affects.
2. A reaction is written once, in `Elements`, `Damage` or `Substances`, or (a new family) in a new class of the same kind with a row in this table. A check beside it proves it with a stand-in that is no spell (`tests/checks/water_stand_in.gd` (removed 2026-12-18), `wind_stand_in.gd`, `shot_stand_in.gd`; `laws_check` and `interaction_check` use them).
3. What a person sees and hears of a law (the steam, the hiss) is made in the law, so it is the same whatever the cause.
4. A thing's own element (a creature's `weak`/`resist` school, a spell's colour) is an element tag, not a law.

**Still not laws (known; convert when touched):** freezing water is Frost Bridge's own effect (`Pond.freeze_span`) and not "cold on water"; Ice Prison and Frostbolt apply their own freeze and slow to the target (the longer hold on a wet body is a law: `Substances.frozen_for`); Insect Plague turns away from a Barrier by its own area test; Hex multiplies damage by its own check (`Hex.multiplier`); Mirage and Lily Pads are specific; lava and water in a pond meet nowhere.
