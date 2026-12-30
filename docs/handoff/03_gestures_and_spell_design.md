# Gestures and spell design

## How a stroke becomes a spell

1. **Recording:** the player holds one or more mouse buttons. Every button pressed during the stroke is added to
   `_active_mask`, so Left then Middle counts as Earth. Points are recorded relative to where the press began.
2. **On release** (`Caster._end`):
   - **Too short:** a stroke shorter than `MIN_STROKE_LENGTH` (20 px) is ignored.
   - **Recognizer:** the `$Q` point-cloud recognizer (`QRecognizer`, backed by `addons/q_recognizer_cpp` when built, and `GestureLibrary`) scores the stroke against **only the templates bound to that button combination** (`GestureLibrary.recognizer(options.keys())`). This restriction is why a Stonefall can't come out as a Tornado.
   - **Disambiguation & measurement** (`StrokeReader.read`): distinguishes upward-opening V cones (`_is_v` -> `icicles`) and horizontal-then-up L strokes (`_is_across_and_up` -> `flame_wall`), then `_measure()` populates placement fields in `reading.info` (radius, center, cone span, line endpoints, etc.) using `StrokeMeasure` and `GestureTemplates.bounds`.
   - **Thresholds:** a score below `tolerance` is a misfire, which costs stamina and plays a fizzle. A recognized shape with no spell on those buttons is also a misfire.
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
2. **Gesture examples & baking:**
   - Add stroke examples under `data/gestures/` and bake `data/gesture_clouds.bin` with `godot --headless --path . -s tools/bake_gestures.gd`.
   - Add any placement measurements needed in `StrokeReader._measure()` (`scripts/gesture/stroke_reader.gd`).
3. **Preview:** add `preview_points("my_shape")` in `GestureTemplates`, plus `preview_ground` if it must start on the ground.
4. **Routing:** a simple effect needs nothing (its resource names the script). A spell that needs more gets a recipe in one of the four tables (`CasterSpells`, `AimedSpells`, `PlacedSpells`, `ShapeSpells`, in `scripts/spells/`) and lists itself in that table's `recipes`.
5. **Tests:** add gesture checks in `tests/unit/test_gestures.gd`.
6. **Drawing on the move:** run `godot --headless --path . -s ai_tools/measure_drift.gd` (about half an hour with `-- hands=0`; without it each attack is also drawn by eight wandering hands, as the AI's is in a fight, which takes hours for the whole table; `only=Push,Eagle` measures those alone and keeps the other rows) and keep the whole table it writes to `data/ai/stroke_drift.json`: a new gesture changes other spells' figures too. It measures the stroke as the hand draws it (`BrainShapes.drawn`: size, both ways round where mirrored, a sided stroke's leftward figures under `leftward`, and an aimed one's at every 45 degrees under `aims`), so a changed `drawn` size needs it too. `misread` lists the ways, in degrees, that an aimed stroke is taken for something else or nothing, and the AI does not aim it there, nor between such an angle and the next it was drawn at (#283, #430; `angles` measures only that). Each way is drawn a hair to each side of it, so one lying right on a reading's edge (20 degrees off upright is a wall's) counts as misread. A spell with no row, or a row for another size, fails the spell audit.
   **How often a hand draws it:** also run `godot --headless --path . -s tools/measure_read.gd` and keep `data/ai/stroke_read.json` (about 40 minutes; a new or changed gesture changes other spells' figures too, so run the whole of it). `tests/unit/test_brain_reads.gd` fails until it is run.
7. **AI data:** in the spell's `.tres`, set `strikes` (used against someone) or `helps` (cast for oneself), and `drawn` if its shape is put somewhere (explained on `Spell`). No per-spell code in `scripts/brain/`.
8. **Run** `python tools/test.py tests/unit/test_gestures.gd` and `tests/audit/test_spells_audit.gd`. Every check must pass.

## Testing pitfalls already found

- **Shaky strokes:** shaky tests use slow sinusoidal wobble plus pixel noise. Thresholds tuned on perfect strokes
  fail on real hands.
- **Preview too small:** a preview drawn too small (a short Push tail, a shallow crack zig) fails at 0.7x size.
  Make previews bold.
- **Template collisions:** a `$Q` template from another school can steal a match if templates aren't restricted
  to the held buttons. That is why `GestureLibrary.recognizer` restricts by button mask.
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

Seven schools, each cast with its own mouse buttons (see `SpellData.SCHOOL_BUTTONS`; players see the school names via `SpellData.school_name`). A shape may repeat in two schools only
where it makes sense for both, and two spells on one button combination never share a shape.

- **Fire / Pyromancy** (Left, orange `#ff6a2a`): burning, heat, lightning from the sky, light and smoke. Spark is Fire but stays
  lightning-yellow (`SpellData.SPELL_COLORS`).
- **Water / Aquamagy** (Right, cyan `#7fd8ff`): slowing, freezing, solid ice you can stand on, dousing, floods. Control rather than
  burst damage. Ice is part of Water.
- **Air / Aerokinesis** (Middle, pale silver `#d8e4ee`): pushing, deflecting, shields, wind. Little or no damage.
- **Earth / Terramancy** (Left + Right, brown `#b8864a`): stone, ground, sand, weight. Slow, heavy, terrain-shaping.
- **Flora / Druidry** (Left + Middle, green `#6fcf6a`): plants and beasts. Plants grow, hold and trap, and every one of them burns.
- **Shadow / Umbramancy** (Right + Middle, purple `#7a5aa0`): sight, decoys, curses and gravity.
- **Blood / Necromancy** (Left + Right + Middle): blood, bone, life-drain and undead; spells spend **max stamina**.

## Interactions (physical consistency)

- **Fire and ice:** Fire melts icicles and Blizzard snow; Frost puts out fire patches.
- **Lightning and stone:** lightning hits a Stone Wall instead of whoever is behind it.
- **Push and hazards:** pushing an enemy into Mudslide or fire makes those hazards a combo.
- **Wind and fire:** Tornado carries fire patches, becoming a fire whirl (`Tornado.ablaze`).
- **Force and ice:** a frozen enemy shatters with Force or Earth.
- **Implemented laws** (see "The world has laws" below): cold and water put fire out (`Elements`, `quench`); fire bakes a Mudslide dry; Spark sets plants alight and, landing in a pool, shocks whoever stands in it clear of the bolt. A new fire joins the `"fires"` group, gets a `quench` if water should stop it, and says where it burns with `fire_profile` (`FireQueries.fire_points`).

## Notes on specific complex spells

- **Vacuum** (Air, `Lungs.smother`): draws air out of one wizard's lungs; breaks when the caster casts again or is hurt.
- **Updraft** (Air): a lasting column; any number; lifts by adding to `velocity.y`.
- **Silence** (Shadow): a ring in which `Wizard.silenced()` is true, disabling casting and refusing chants (`is_muted`).
- **Fight or Flight** (Blood): by a seeded coin flip the target either fights (`rage_time`: casts random known spells) or flees (`fear_time`, `afraid_of`: cannot walk toward the caster).
- **Sinkhole** (Earth): `RockWorld.dig` permanently cuts the rock outline (and castle slabs, mountain ridges, or the waiting room's height line). `Sinkhole.fit` lays the drawn U onto the world.
- **Sneak** (Shadow): fades the wizard (`Wizard.fade_time`, synced via `FADED`).
- **Hunter's Mark** (Blood): `HuntersMark` keeps an edge arrow (group `"hunts"`) on the nearest other wizard; only the caster's machine shows it.

All spell definitions live in `data/spells/*.tres` (source of truth). Design each new spell against the rules in `AGENTS.md`.

## Rituals (typed)

- **Said once, kept for the match** (`Ledger.LASTING`, `Ledger.settle`): Land, Insight, Skystep, Swift Feet, Darkvision. The gift stays through every world once the chant works.
- **Chanting needs breath:** nobody can chant while `Lungs.holding()` (under water, in Deep Breath, or `smothered` by Vacuum). While held without Deep Breath, air (`breath`) runs down and then the wizard suffocates.
- **Dowsing** (`Dowsing`, `EdgeArrows` group `"dowsings"`): fixes an arrow at the screen edge on the nearest unread page; goes when read, and chanting again looks for another.
- **Full list:** `RitualInput.RITUALS` in `scripts/arena/ritual_input.gd` holds every chant: toggles (`minimap` Rite of the Land, `insight` Chant of Insight, `scrying_eye` Chant of the Scrying Eye), buffs/utility (`boundless` Blessing of the Wellspring, `double_jump` Blessing of Skystep, `rift` Incantation of the Fool's Gate, `haste` Charm of Swift Feet, `deep_breath` Blessing of the Deep Breath, `dowsing` Chant of Dowsing, `darkvision` Charm of Darkvision), and the eight healing chants (`mending`, `rest`, `recovery`, `stitch`, `gamble`, `long_rest`, `second_chance`, `restoration` — laws in `Mending`).
- **Chants are Latin-ish and grammatical-sounding.** Longer chants are for stronger effects.
- **Accuracy sets power.** Stopping partway does nothing; garbling below 0.6 backfires.
- **Text:** the spellbook shows each ritual's name, chant and one short line. Never repeat "costs no stamina".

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
2. A reaction is written once, in `Elements`, `Damage` or `Substances`, or (a new family) in a new class of the same kind with a row in this table. Guard it with stand-in tests in `tests/unit/test_laws_and_states.gd`.
3. What a person sees and hears of a law (the steam, the hiss) is made in the law, so it is the same whatever the cause.
4. A thing's own element (a creature's `weak`/`resist` school, a spell's colour) is an element tag, not a law.

**Still not laws (known; convert when touched):** freezing water is Frost Bridge's own effect (`Pond.freeze_span`) and not "cold on water"; Ice Prison and Frostbolt apply their own freeze and slow to the target (the longer hold on a wet body is a law: `Substances.frozen_for`); Insect Plague turns away from a Barrier by its own area test; Hex multiplies damage by its own check (`Hex.multiplier`); Mirage and Lily Pads are specific; lava and water in a pond meet nowhere.
