# Codebase map

Godot 4.7.2 and GDScript. The main scene is `scenes/menu.tscn`, the first screen (play alone, host, join), which leads to
`scenes/lab.tscn`, the waiting room. Its portal opens `scenes/world.tscn`, a generated world. Two autoloads: `Sfx` (`scripts/core/sfx.gd`)
and `Net` (`scripts/core/net.gd`, network play: see `11_network_play.md`).
`Net.looks` (`scripts/core/net_looks.gd`, `NetLooks`): how each seat looks: `look_of`, `look_of_seat`, `rival_look`, and the looks people have said they chose (`chose`, `forget`). Split out of `Net` for the 20-public-method limit, as a job of its own (issue #37).
The viewport is 1280x720, with stretch mode `canvas_items`.

## Where the scripts live (`scripts/`)

`core/` (autoloads, spell and page data, the match's records), `wizard/` (the body and its pieces), `brain/` (the AI wizards), `arena/` (the arena, worlds, rituals, casting, the waiting room, the tutorial, portals),
`creatures/` (mobs and what they shoot), `scenery/` (living scenery and backdrops), `terrain/` (ground, pools, gates, bonfires, pages on the floor), `screens/` (menu, intro, library, spellbook and the other whole screens),
`ui/` (hud, camera, cursor, tooltips), `fx/` (effects and art helpers), plus `gesture/`, `spells/` (the effects) and `world/` (generation). Shaders sit beside the script that uses them.

**What a wizard is asked to do** reaches it only as one `InputRecord` a physics tick (`wizard/input_record.gd`): a person's keys, mouse and typing make it (`wizard/person_input.gd`), a brain fills it (`wizard.pad`, `wizard.pen`, `brain.chant`). The body reads `wizard.pad`; strokes are read by `Caster.read(record)`; chants go into `wizard.chant_box` (`wizard/chant_box.gd`), which `RitualInput` shows to the person. A brain never writes a wizard's fields. See `29_authoritative_server.md`, "Stage 2 as built".

## How a frame of the game fits together

```
Arena (scripts/arena/arena.gd)            the base of the waiting room and the world: the player, spells, rituals, HUD
 ├─ Backdrop                         parallax scenery (CanvasLayer -20 sky + Parallax2D layers)
 ├─ Terrain                          tiles, collision strips, props
 ├─ Player (scenes/wizard.tscn)      the human wizard: CharacterBody2D, origin at the feet; Camera2D (zoom 1.5) inside
 ├─ Caster                           reads mouse strokes and emits cast_resolved
 ├─ Wizards (scenes/wizard.tscn)     the three rivals: the same body, driven by a WizardBrain, each with its own Caster
 ├─ Mobs (scenes/mob.tscn)           enemies (no wizards)
 ├─ spell nodes                      SpellEffect, FireBreath, StormCloud... added as children of Arena
 ├─ Hud (CanvasLayer 3), Spellbook (5), RitualInput (10), DebugPanel (20), Minimap
```

There are no waves. The waiting room's portal loads a world from a seed (`World.next_seed`).


## World coordinates

- **Tiles:** `ArenaGen.TILE = 32` world px. `GROUND_ROW = 6`, so the ground surface is at **y = 192**.
  y grows downward.
- **Map size:** 12 chunks x 6 columns, columns -36..35, with stone side walls. `ArenaGen.left_edge()` and
  `right_edge()` give the walkable span.
- **Chunks:** `ArenaGen.CHUNKS`, 6 rows above the ground. The ground is smooth waves (`ArenaGen._ground_heights`,
  stored in `ArenaGen.column_heights`), and each chunk's structures stand on the rounded ground of their column. Use
  `ArenaGen.surface_y(cells, col)` for where ground is in a column; the flat `GROUND_Y` is only a fallback. The end
  chunks are always flat and open.
- **Origins:** characters have their origin at the feet. Use `center()` for aiming and distance checks.
- **Helpers:** `SpellTargets.ground_below(world, point)` hits ground or platforms; `drawn_ground` is what a spell drawn at a point lands on (a bough or plank included, drawn on it or in its wood); `solid_below` hits ground
  only. Both find it however far down it is, and a point in the ground is over the top of it (the ground is found by its group, `"terrain"`).

## Physics layers

| Bit | Layer | Notes |
|---|---|---|
| 1 | terrain | stone walls, ice blocks, and every Area2D spell by default |
| 2 | mobs | |
| 4 | player | |
| 8 | mob_barrier | unused now (the old solid Firewall) |
| 16 | platforms | one-way |

The player and mobs collide with mask 17 (terrain and platforms). The player and mobs
never block each other.

## Scripts

### Core flow
- **`arena.gd`:** builds the map (the waiting room and the world override `_build_map` and `_begin_encounter`), wires
  every signal, and hands the rest to pieces it holds: `arena.casting` (`Casting`, `scripts/arena/casting.gd`: a read stroke, one path for every wizard, what refuses a cast, what it
  costs, the misfire and the flourish), `arena.spawner` (`SpellSpawner`, `scripts/spells/spell_spawner.gd`: what each spell conjures and where it lands, from four tables of
  recipes, `CasterSpells`, `AimedSpells`, `PlacedSpells` and `ShapeSpells`, each recipe given a `SpellCast`; a spell with no recipe is the simple effect its resource names),
  `arena.rituals` (`Rituals`, `scripts/arena/rituals.gd`: the chant box, what each chant does, the bonfire, the Rift, the Scrying Eye; where a Rift may lead in a world is `RiftPlaces`, `scripts/arena/rift_places.gd`) and `arena.insight` (`InsightTip`: the
  hover tooltip). The arena itself keeps the rpc calls (`kindle`, `show_chant`, `show_eye`, `spawn_seen`), which must stay on the node. `_is_ground_at` decides where a
  Stone Wall may start: the ground, a platform, or another stone wall.
- **`arena_gen.gd`:** chunk-based map generation and the `BIOMES` table (tiles, backdrop, props per level).

### Player
- **`wizard.gd`** (`class_name Wizard`, groups `"wizards"`, and `"player"` for the human only): movement (coyote time, jump buffer, variable jump height, S drop-through), stamina, HP,
  debuffs (mute, root, blind, slow), Barrier (a pixel bubble) and animation. Pieces it holds, each reached by a field: `wizard.bear` (`WildShape`: the bear and its claws), A bear and a golem have a hitbox of their own, the size of the standing picture, given by `FormBody` (`form_body.gd`) on every change; code that needs a body's size asks it, and a form that does not fit says "Too big" (#405).
  `wizard.pen` (`Pen`: the stroke a brain's wizard is drawing), `wizard.safe_place` (`SafePlace`: where it last stood safely), `wizard.lungs` (`Lungs`: the breath, and the water or lava the wizard stands in), `wizard.pad` (`Pad`: what a
  brain asks of the body, or a person's keys, said the same way) and `wizard.vine` (`VineHold`: hanging on a Liana).
  The rest of the wizard is split into static helper classes, each taking the wizard as its first argument (`w` or `wizard`), so `Wizard` keeps only the
  public names that engine code and other scripts reach by name (about 20). They sit in `scripts/wizard/`: `WizardStatus` (what the wizard has and is: shield,
  faded, blind, muted, rooted, slowed, the status text, grants), `WizardBody` (stamina spend and drain, the max, drowning, sleep, death, timers),
  `WizardMotion` (walking, carrying, falling, flying, steering, sinking, the surf), `WizardRescue` (getting a body back that cannot get out by itself, a fall out of the world included), `WizardShow` (how it looks: the parts, paint, the cast and punch
  animations, the shadow, `shifted()` for the bear and golem shapes), `WizardHand` (input, the hand a brain or person reads, the caster), and `WizardNet`
  (what another machine sees and is sent, the name a network wizard has, who drives it).
  - **Animations** (`ANIMATIONS`): idle, run, jump, fall, cast (staff held up while drawing), release
    (a thrust), hit, death.
  - **Frames** come from `art/chars/wizard`.
  - `mouth()` gives the Fire Breath origin.

### The waiting room
- **`lab.gd`** (`scenes/lab.tscn`, the waiting room the first screen leads to): extends `Arena` and overrides its `_where_are_we`,
  `_build_map` and `_begin_encounter`. A long map with a lava pit, a gap, a pond, dummies and a turret; infinite
  stamina, health that comes back, night on N, reset on R. Its portal starts a match in `scenes/world.tscn`; the worlds are described below.

### Casting
- **`gesture/caster.gd`:** hold buttons, record points, release, then `_end()`; draws the trail.
  - `_end()` hands the stroke to `reader` (`StrokeReader`, `gesture/stroke_reader.gd`), which runs the $1 recognizer restricted to the held buttons' templates, asks every
    shape detector the buttons allow (`_detect`), claims the first that finds its shape in the order they rule each other out (`_read_shapes`), and settles what is left
    (`settle`: flicks, walls, a cross or a flame that is not one). The answer is a `StrokeReading` (gesture, score, `info`, the ring's split and centre).
  - `_resolve` turns the reading into a cast: it emits `cast_resolved(spell, targeting, origin, aim, info)`, or `misfired`.
  - `cast_stroke(mask, points)` lets the AI wizards and the tests cast without a mouse.
- **`gesture/stroke_shapes.gd`** (`StrokeShapes`) and **`stroke_measure.gd`** (`StrokeMeasure`): the detectors, all static and pure (points in, answer out): the named shapes (a ring
  with a line, a V, a coil, a feather, a cloud, a cross...) and the plain measures (extent, centroid, turning, crossings, `to_world`).
- **`gesture/gesture_templates.gd`:** the $1 templates, `ALIASES`, `preview_points(gesture)` (the spellbook
  picture, which is also the stroke the wizard draws), and `preview_ground`.
- **`gesture/unistroke_recognizer.gd`:** the $1 recognizer. `recognize(points, only)` limits it to the named
  templates.
- **`spell.gd` and `res://data/spells/*.tres`:** one `Spell` resource per fast spell (school, gesture, targeting, cost, draw, effect,
  damage line, the size that scales its cost, the effect script's path). Edit them in the inspector.
- **`spell_data.gd`:** loads those resources into `SPELLS` (name -> `Spell`), plus `SCHOOL_COLORS`, `SCHOOL_BUTTONS` and `bindings()`.
- **`status_effects.gd`:** the player's timed conditions, each a `Timer` node (`slow_time`, `haste_time`... are properties over it).
- **`scenes/hud.tscn`, `ui/theme.tres`, `hud_bar.gd`, `edge_arrows.gd`:** the HUD is a scene on a project-wide Theme.
- **`ritual_input.gd`:** the typed incantation box and `RITUALS`.
  - Accuracy uses edit distance.
  - An unfinished chant (a good match to the chant's start) fizzles harmlessly.
  - Below 0.6 accuracy a chant backfires (handled in the arena).

### Spells (`scripts/spells/`)
- **One script per effect.** Every spell's effect in the world is its own script; there is no shared script that
  branches on the spell's name.
  - `spell_effect.gd` (`SpellEffect`) is a small base for the simpler effects: it holds `spell`, `caster` and the
    life timer, and calls `_begin` (start), `_act` (each physics frame) and `_finish` (end) on its subclasses.
  - Its subclasses: `projectile.gd` (the base of every shot), `fireball.gd` (Ignite), `ice_spear.gd` (Frostbolt), `firewall.gd`, `icicle.gd`, `blizzard.gd`,
    `push_zone.gd`, `gust.gd`, `stone_wall.gd`, `spark_strike.gd`. The arena picks one in `_new_effect`.
  - Standalone effects: `fire_breath.gd`, `tornado.gd`, `ice_prison.gd`, `abyss.gd`, `mudslide.gd`,
    `boulder.gd` (Stonefall's rock), `lava_ball.gd` (a volcano's shots; the ashlands' `Eruption` throws them), `earthquake.gd`, `smoke_screen.gd`, `flare.gd`,
    `frost_bridge.gd`, `geyser.gd`, `tsunami.gd`, `spore_puff.gd`, `eclipse.gd`, `hex.gd`, `decoy.gd`.
  - **Plants** extend `flora_spell.gd` (`FloraSpell`), which gives them fire damage: `bramble.gd`, `liana.gd`,
    `flytrap.gd`, `lily_pads.gd`. Fire touching one (`SpellTargets.fire_touching`) burns it away.
  - **Ponds** (`scripts/terrain/pond.gd`): water or lava sunk in the ground, which Frost Bridge freezes and Lily Pads float on. Drawn behind the ground so only the hollow shows; a water pond puts out fire shots (`shots` + `fires`) that fall in. Its liquid really flows (`scripts/terrain/liquid_grid.gd`, chapter 12): a pit dug beside it fills from it. Piranhas, ice and the wizards' map of the ways follow it, and Geyser and Tide Surf lift, carry and spill real water (chapter 12).
- **`sight.gd`** (`Sight`): whether one thing can be made out from another (smoke, an eclipse, pictures drawn over it), asked by the brains' eyes, creatures, the spells that need to see their mark, the smoke veil and the dedicated server. A wizard and a `Decoy` are asked over the same body (`scenes/wizard_hitbox.tscn`, which `wizard.tscn` holds too). What the pictures let through of a body is worked out once a tick for where it stands (`body_shares.gd`, `BodyShares`), and every looker adds only what depends on them: smoke, the eclipse, the light, their screen. A picture that can hide joins `"covers"` and reads what it lets through from its own alpha (`PictureCover`).
- **`touching.gd`** (`Touching`): whether what is drawn has touched a body: the thing's own shape, the size of its picture, against the body's collision shapes where they are now (`Shape2D.collide`). `touches`, `sweeps` (a dash), `touched` (all bodies); `Pieces` is one shape put together of many (a fire's flames); `of(body)` once for many drops; `column` (an Updraft's, a Geyser's). A wizard only supposed to stand somewhere is **`supposed_wizard.gd`** (`SupposedWizard`): `wizard_at(feet)` and `stood_in` for where the AI or its planner supposes one; `would_touch(shape, at, point)` for `danger_at`, which stands a wizard's hitbox under the point the AI asks about. A new hit test asks these two, never a distance to a middle with a number added for the body (#366). A blow of the body asks **`scripts/wizard/fist.gd`** (`Fist`): the shape of the frame it lands in, which ends at the first stone. **`drawn.gd`** (`Drawn`) traces a shape from a picture (`BitMap.opaque_to_polygons`), once, for whatever is struck with what is drawn: punch, claws, golem, Scythe, a Geyser's mound, a lava ball's burst (`lava_splash.gd`), flames.
- **`spell_cast.gd`** (`SpellCast.start_of`, `start_ahead`): the one answer to where what a cast sends starts, by `Spell.leaves` (the gem, a little ahead of it, the mouth, or the middle of the body when that is shut off). The recipes and the AI (`BrainAim`) both ask it (#427).
- **`wizard_stance.gd`** (`WizardStance.turned`, `turned_after`, `mouth`, `tip`, `launch_tip`): the one answer to which way a wizard's body is turned and where that has its mouth and weapon. `Wizard.facing` is the way it walks; `look_dir` turns the picture from it (a cast, the pen, a pull, a shove). Whatever has to be where the picture has it asks `turned`, not `facing` (#429). Which way a cast turns the body is `SpellCast.turns_to`: a shot goes from the side its stroke ended on and turns its caster only where it would go through them, so the AI ends a stroke on the side it aimed from (`BrainAim.solve`, `ending_beside`).
- **`beam.gd`** (`Beam`): Eldritch Blast and Jolt: a band from the staff to the first stone (`to_stone`), as thick as its picture, that ends at the first body it meets.
- **`spell_targets.gd`:** who can be hurt (`affects`, `hurt`, `all`, `hurt_within`; no sides), the ground (`ground_below`,
  `solid_below`, `drawn_ground`, `surface_over` (rock only, for what digs); a pool's run over it and floors built on: `open_ground.gd`), fire (`fire_points`, `fire_heat_near`) and `shot_damage`.
- **Conventions:**
  - Every spell joins the `"danger"` group, and implements `danger_at(point)`, which the AI wizards
    use to avoid hazards.
  - Spells find each other through groups, never by scanning the arena's children: `"fires"` (anything burning),
    `"clouds"` (blizzards, smoke and spores, which wind dissipates; each has `dissipate()` and `span()`),
    `"shots"` (enemy bolts, projectiles and lava balls), `"rocks"` (boulders), `"lasting"` (lasting effects), `"earthquakes"`, `"breakables"` (stone walls, boulders and trees: `take_blow(shape, at, damage)`),
    `"covers"` (pictures drawn over wizards that can hide them: each has `drawn_box()` and `lets_through(point)`), `"smoke_plumes"` and `"eclipses"` (see `Sight.blocked`), `"flora"`, `"climbables"` (Liana),
    `"ponds"`, `"decoys"`, `"hexes"`, `"flares"`, `"lily_pads"`, `"by_middle"` (a danger that works on a body's middle alone, so the AI asks it of one point, not of all of a bear or golem: a Black Hole, whose pull is a field on the body as a whole).
  - Check what a node is with its class (`node is Projectile`), not by comparing spell names.

### Creatures
- **`mob.gd`:** (a giant's stomp is `mob.stomp`, `Stomp`; what a blow as drawn meets is `mob.reaching`, `MobBlow`; who a creature is after and whether it can see them is `mob.prey`, `MobPrey`; every blow lands through `Blows.land`, which sends it to the machine that drives the body)
  - `Mob.kinds` loads one `MobKind` resource per kind from `res://data/mobs/` (edit them in the inspector); each gives: role (melee, ranged, wizard), art, school, weak, resist, hp, damage, speed,
    effect and shot. The kinds and where each lives are in `06_enemies_and_ai.md`.
  - Creature frames are built by `CharFrames`. The shader `mob.gdshader` adds a slight school tint, a 1 px
    school-coloured outline, the hit flash and the frozen look.
  - Every attack is telegraphed: a melee wind-up, a shooter's charge.
- **`world.gd`** is being split the same way: `world_creatures.gd` (`WorldCreatures`, `world.creatures`: the roaming dead, knights and giant, and the host's sharing of them) and `world_scenery.gd` (`WorldScenery`, `world.scenery`: landmarks, the biome's living scenery one function per biome, the sea, the clouds, the jungle thickets; it holds the gale, the squall, the sea plan and the timed nodes). `world_pages.gd` (`WorldPages`, `world.pages`: where the pages lie, the clusters by the spawns, the sky's rising pages, a fallen wizard's book). `match_end.gd` (`MatchEnd`, `world.match_end`: falling out and watching, winning, the stats, the epilogue). `world_stages.gd` (`WorldStages`, `world.stages`: the portal's warning, pull and collapse into the next world). The `@rpc` methods stay on `World` as stubs that call these.
- **Between machines, in every arena:** `reveal_net.gd` (`RevealNet`, `arena.reveal`: what the server tells a person of rivals), `thing_net.gd` (`ThingNet`, `arena.things`: what becomes of the things spells leave in the world), and in the waiting room `room_care.gd` (`RoomCare`: a wizard there never runs out and gets up again). See `11_network_play.md`.
- **`wizard_brain.gd`:** the AI wizards (see `06_enemies_and_ai.md`); `sky_brain.gd` in the sky.
  How it decides is in `25_ai_decisions.md`; each part is a `RefCounted` given the brain and its wizard.
  Knows: `eyes.gd` (`Eyes`), `brain_sight.gd` (where rivals were seen, decoys), `brain_notice.gd` (the things it has set eyes on, and what harms as remembered), `brain_explore.gd` (where it has looked; frontier exploration), `brain_belief.gd` (what it believes of each rival), `brain_danger.gd`, `brain_ground.gd`, `brain_picture.gd` (the shared store), `brain_priors.gd` and `brain_moves.gd` (figures from recorded matches).
  Scores: `brain_attack.gd`, `brain_threat.gd`, `brain_self.gd`, `brain_stamina.gd`, `brain_hands.gd` (everything the hands can do), `brain_places.gd` (everywhere the feet can make for), `brain_goals.gd` (errands).
  Carries out: `brain_hand.gd` and `brain_strokes.gd` (strokes), `brain_aim.gd` (from where a cast leaves to the point it is meant for: way, distance, fall), `brain_chant.gd`, `brain_travel.gd`, `move_do.gd`, `move_plan.gd`, `move_map.gd`, `move_body.gd` (ways made by spells), `brain_ways.gd` (the ways it has found to pages and places to look at, and "not paid for yet" told apart from "no way"), `plan_budget.gd` (the thinking about ways that one match's wizards share each physics tick; held by `MatchState.plan_budget`, chapter 30). `brain_level.gd` is the nine levels; `sky_places.gd` and `sky_goals.gd` serve the sky.
- **Other pieces:** `enemy_bolt.gd` (a turret's or sentinel's shot, reflectable), `hazard.gd` (burning ground where a volcano's lava lands).

### Visuals
- **`terrain.gd`:** the ground is one smooth surface: `_build_edges` takes the column tops, `_draw_ground` fills it
  with the biome's earth and a grass band, and `_build_collision` adds one sloped block per column. Stone, pillars
  and platforms are still drawn and collided cell by cell (merged strips, wooden planks).
- **`backdrop.gd`:** `PLACES`, the per-biome sky and Parallax2D layers. Vertical scroll is 1.
- **`pixel_fx.gd`:** `PixelFx.frames`, `sprite` and `play` for the strips in `art/fx`.
- **`char_frames.gd`:** builds a SpriteFrames from `<anim>_<n>.png` files, cached per folder.
- **`pixel_art.gd`:** **generated**; frame sizes and body boxes. Don't edit it by hand.
- **`fx.gd`:** Kenney soft particles (sparks, smoke, glows). Allowed as accents on top of pixel art.
- **Small helpers:** `shatter.gd` (pixel shards), `float_text.gd` (damage numbers), `game_camera.gd` (screen
  shake), `bonfire.gd`, `portal.gd`.
- **`hud.gd`:** the stamina bar, title, banner, portal arrow, pause and game-over screens. Uses the pixel
  fonts Jersey 15 and Olde Tome.
- **`spellbook.gd`:** the pixel book (`art/ui/book.png`, 8 frames of 475 x 400, drawn by `tools/make_book_art.py` at `Spellbook.DETAIL` (2.5) times the detail of the layout units every place measures the book in; frames 0 closed, 1-2 swinging open, 3 open, 4-7 a leaf turning, `Spellbook.turn_frames`), `MouseIcon` and `StrokePreview` drawn on the book's
  pixel grid, and the pages.
- **Other UI:** `minimap.gd`, `debug_panel.gd`.

### Sound
- **`sfx.gd`:** `Sfx.play(name, at=null, volume_db, pitch_spread)`. Files named `name_1`, `name_2` and so on are
  random variants of `name`. The `VOLUME` table balances loudness.
- **`music.gd`** (autoload `Music`): `Music.play_for(place)` crossfades to that place's track (`TRACKS`, files in `music/`), on the Music bus. See `05_audio.md`, "Music".

## Tools (`tools/`)
- **`prepare_gothic_art.py`:** builds the backdrops that still come from the GothicVania packs. See its docstring for the folders it expects.
- **`prepare_art.py`:** Kenney particles and most sounds.
- **`make_sounds.py`:** the layered spark, blink, push and fire_breath sounds.
- **`itch_download.py`:** fetches free itch.io pages.
- **`audio_profile.py`:** describes sounds in numbers.

## World, match and pages

The match (a last-wizard-standing race for pages) runs on these. `World` extends `Arena`, so the base code still applies.

- **Match:** `match_state.gd` (`MatchState`): the four worlds, their timers and seeds, and which biome each takes (`biome_of`, a shuffle of the biomes by the match's seed). `portal_collapse.gd` tears the portal open when a world gives way.
- **World:** `world.gd` builds each world, places the wizards and follows the one you watch.
- **Building without a freeze (#93):** the loading screen stays up as a cover (`MatchHost.go_under_cover`, `scripts/core/match_host.gd`) while the world under it is built a step a frame with the tree paused (`world_build.gd`, `WorldBuild`, `world.building`; the steps are `Arena._build_steps`, which other rooms run all at once). Tiles, ways, outlines and the brains' and caster's tables are made on a worker thread (`scripts/world/world_gen.gd`, `WorldGen`), the first world's during the opening cut-scene (`MatchHost.prepare_world`). A world is `MatchHost.current` while still building: wait for `world.building.finished` (or `building.done`) before reading it, and listen to `MatchHost.changed`, which is said only once it may be played. Keep any new build step short (about 50 ms) or give it a thread.
- **World generation:** `scripts/world/`. `world_graph.gd` (halls, tunnels), `world_builder.gd` (carves the halls and tunnels; `build` is `_plan_halls`, `_carve_halls`, `_raise_castles`), `castle_builder.gd` (`CastleBuilder`: one castle, its walls, floors, stairwells and windows), `make` builds a whole world and throws away one that is not `sound`), `surface_gen.gd` (the surface: one biome to a world; `BIOMES` lists them), `tile_grid.gd` (one byte per tile), `rock_world.gd` and `contour.gd` (chunked drawing and collision), `incantation.gd` (the seed words).
- **Walking:** `walkways.gd` (where a wizard can stand, and the moves between), `world_nav.gd` (path finder over those), `wizard_route.gd` (follows a path), `wizard_brain.gd` (what the AI wizard goes for, when it fights, what it casts).
- **Pages:** `pages.gd` (deals the starting pages and lays the rest), `ledger.gd` (one wizard's pages), `page_pickup.gd` (a page on the map).
- **Terrain pieces:** `rock_wall.gd`, `spike_bed.gd`, `gas_bank.gd`, `piranhas.gd`, `sentinel.gd`, `rope_ladder.gd` (the jungle's vines now; the castle has stairs), `jungle_tree.gd`, `canopy_bridge.gd`, `critter_flock.gd`, `mist_bank.gd`, `light_shaft.gd`, `squall.gd`, `avalanche.gd`, `ice_sheet.gd`, `lava_surge.gd`, `ember_rain.gd`, `crypt.gd`, `cave_life.gd`, `falling_rock.gd` (the biomes' living scenery: see `WorldScenery.raise_biome_life`), `mountain_gale.gd` and `snow_cloud.gd` (the snowy peaks' wind and drifting clouds), `wand_cursor.gd` (autoload: the mouse cursor is a CC-BY wand whose jewel takes the colour of the school being cast; it points as an ordinary cursor does on the first screen and while the game is paused; `Back` buttons have their own theme look in `ui/theme.tres`), `swing_stair.gd` (`SwingStair`: every stair of the castle is one: thirteen planks of brick in three stairwells, one in each room of the castle (shafts cut through the floors; only the middle room's goes down to the cellar), each hinged at a landing and swinging among landings on other floors after a stay that is a different length each time (the first is far more varied, so the stairs of a world do not set off together), swinging slowly and heavily, as stone does (no bounce), with an uneven underside; a one-way platform that carries whoever stands on it; its pose follows the seed and its own clock, so every machine agrees; the wizards' route waits at a landing until one joins it, then rides it; it has no sign or rune on it (the owner found a star senseless); see `WizardRoute._ride` and `CastleBuilder.WELL_WIDTH`; the castle's old fixed stairs are gone), `mountain_ridges.gd` (the peaks' second range: ridges standing behind the ground, their flanks climbing in runs of different steepness with treads between and a broken crest, as the ground in front is, one-way slopes like the castle's stairs, S on top drops to the ground; a Sinkhole drawn on a ridge's top sinks the ridge (`dig`, `top_at`, `holds`); the AI does not use them), `library.gd` and `library_screen.gd` (what this machine remembers of the matches played on it, with a button on the first screen: a shelf of cards a row for each school, face down until found, a star on a page that has won a match, and a plate at the top that counts them under the same star), `credits.gd` (the names and license notices, shown as the Library's Credits tome), `tutorial.gd` (the tutorial room, a `Lab` with a page for each school).
- **Other:** `intro.gd` (the cut-scene), `weather.gd`.

## Tests (`tests/` (removed 2026-12-18))
- **Two folders:** `checks/` holds every pass-or-fail check (the test suite (removed 2026-12-18) runs them) and `tools/` the simulations, the performance runs and the measuring scripts.
- **`test_gestures.gd`:** every spellbook picture, at three sizes, shaky and mirrored, plus rotated cones.
- **`showcase.gd` / `showcase.tscn`:** scripted scenes that save screenshots. The testing chapter went with the suite (removed 2026-12-18).


## Added with the later spells

- `scripts/spells/`: `barbs.gd`, `thorn.gd`, `pebble.gd`, `hailstorm.gd`, `hail_stone.gd`, `featherfall.gd`, `thorn_whip.gd`, `insect_plague.gd`, `leech.gd`, `mirage.gd`,
  `flaming_sphere.gd`. Raise Dead has no script of its own: `arena._raise_dead` makes a `Mob` (`Mob.master`, `Mob.prey`, `_follow_master`, `_share_raised`).
- `scripts/ui/dowsing.gd` (was `scrying.gd`), `scripts/ui/scrying_eye.gd`, `scripts/wizard/eye_mark.gd`, `scripts/ui/circle_mask.gdshader`.
- Groups: `"leeches"`, `"squalls"` (`Squall.rain`), `"dowsings"`, `"eye_marks"`, `"ground_watchers"` (anything that keeps the ground near it made: a Flaming Sphere, the Scrying Eye's camera;
  read by `World._process`).
- `Wizard.feather_time`, `Pages.start_empty`/`cluster_of`, `WorldPages._lay_clusters`, `Library.rank_of`/`rating_after`/`average_accuracy`, `SpellData.school_name`.

## Added 2026-11-06
- `scripts/core/warmup.gd` (an autoload, `Warmup`): at start-up it loads the pictures and sounds that spells use on other threads (`ResourceLoader.load_threaded_request`), then the spell scripts one a frame on the main thread (never together: a script compiled while its pictures were being read on another core once failed to preload one). Without it the first cast of each spell stalled a frame or several.
- `Mob.shared`: a skeleton the world keeps in step across the network (a roamer or a crypt guard); only these tell the other machines when they fall.
- Group `canopy`: the ledges of a jungle great tree; sky spells (Spark, Boulder) pass through them (`tests/checks/canopy_check.tscn` (removed 2026-12-18)).
- `GameSettings.rival_skill()`: only the skill (0.65) an AI wizard has before it is given a level; there is no setting for it (the waiting room's wall sets the level).
- `Pages.RANGED`: the attacks that reach across a distance; each wizard is dealt one as the starting attack.

- `shadow_self.gd` (`ShadowSelf`, issue #110): Shadow Cast's black shadow. A `Wizard` left out of the group `"wizards"`, one per wizard, never freed while the world stands (ended is `dead` and hidden). `Casting.by` tells it each spell and `Casting.copy` casts it 30 ticks later. `MatchStats.owner_of` credits its blows to the caster; `Interest.tells` always says yes for it. `slam.gd` (`Slam`): the toss, each machine moving the bodies it drives.

## The ocean and the sky (chapter 13)
- `brain_baits.gd` (`BrainBaits`): the false pages a brain has laid (`laid`, `standing`), held as `brain.baits`. Split from `wizard_brain.gd` to keep it under the 20-method lint limit.
- `move_world.gd` (`MoveWorld`, static): what a wizard's moves read of the world from where it stands, each taking the `MoveDo` it is for: `ground_seen`, `gesture_stroke`, `stroke_at`, `safe_beside`, `toward`, `standing_on`, `spot`, `said` (the chant spells, cached), `dear`, `leaps`, `lead`, `until_it_goes_off`, and `kit` (the planner's kit; building it notes the rings it knows of as seen, so do not cut it down).
- `move_planner.gd` (`MovePlanner`): the thinking half of `MoveDo` (issue #37, a pure move): the way it has worked out, the ways asked for and not yet taken up, the tiles it found no way to, and the thoughts of a way into what it has not seen. `MoveDo` keeps one-line forwarders for `ask`, `ask_over`, `ask_before`, `has_thought`, `thinking`, `tick_thought`, `forget_thoughts`, `by_spells`, and reads the planner's `in_hand` for the way it is on.
- `plan_perils.gd` (`PlanPerils`): what the planner knows of the things in the way (flows, pools, the states a move leaves). Owned by `MovePlan` as `_peril`; `_states` is shared by reference with `PlanSpells`.
- `plan_spells.gd` (`PlanSpells`): the spell tables a plan reads, filled once by `learn` from the spells held: `carries`, `launches`, `stands`, `rides`, `climbs`, `touches`, `states`. Owned by `MovePlan` as `_spells`.
- `plan_ride.gd` (`PlanRide`, static): where a ride along the ground or over water would end. The answers are kept on the `MoveMap` (`rides`), as they are the same for whoever asks.
- `plan_ways.gd` (`PlanWays`, static): small answers with no state: `launch_ways`, `id_of`, `cast_key`, `has_any`, `view_then`, `move_of`, `muted`, `stamina_seconds`.
- `plan_leg.gd` (`PlanLeg`), `plan_edge.gd` (`PlanEdge`), `plan_place.gd` (`PlanPlace`): the step, the spell edge and the place the planner works with (formerly `MovePlan.Leg`, `.Edge`, `.Place`).
- `move_queries.gd` (`MoveQueries`, static): what MoveDo answers without its plans: `knows`, `harms`, `stand_near`, `draw_time`, `chord`, `spells_held`, `can_go_by_spells`, `crossed_by`, and the way sums `seconds_of_way`, `stamina_of_way`, `max_of_way` (given `MoveDo.way_legs()`). Split from `move_do.gd` to keep MoveDo at 20 public methods.
- `arena_spawns.gd` (`ArenaSpawns`, static): makes the wizards and mobs of an arena: `add_person`, `add_wizard`, `add_mob`. `arena_debug.gd` (`ArenaDebug`, static): the F1 panel's shortcuts: `clear_enemies`, `summon_far_side`, `learn_every_page`. `screen_fade.gd` (`ScreenFade`, static): `to_black`, `from_black`. `MountainRidges.on_ridge` (static) and `MatchHost.hold_state` / `leave_network_scene` (static). Split from `arena.gd` to keep it under the 20-method lint limit.
- `pond_queries.gd` (`PondQueries`, static): the questions asked of ponds: `water_near`, `surface_below`, `spill` (joins a pool or makes a puddle), `wet_span` and `draw_off` (both take the pond as their first argument). Split from `pond.gd` to keep `Pond` under the 20-method lint limit.
- `pond.gd` (`deep`, `SWIM_DEPTH`: the ocean's sea, laid by `WorldScenery.lay_sea` in lengths), `wreck.gd` (`Wreck`), `air_pocket.gd` (`AirPocket`: where the sea does not reach, group `air_pockets`), `kelp_patch.gd` (`KelpPatch`: slows, and hides what is behind a strand, through `covers`), `driftwood.gd` (`Driftwood`: a one-way platform at the waterline).
- `sky_cloud.gd` (`SkyCloud`: placed from the world's age; a thundercloud warns, then shocks and strikes), `falling_page.gd` (`FallingPage`, a `PagePickup` that rises through the sky and comes round again), `sky_brain.gd` (`SkyBrain`: the brain of a wizard that flies; made by `World.new_brain`).
- `spell_limits.gd` (`SpellLimits.refusal(wizard, spell)` and `SpellLimits.fizzles` (a fire spell cast under water is paid for and goes out in steam in `Arena.spawn_spell`): "No ground" in the sky for spells that need ground, "No need" for Updraft, Featherfall and Rocket Jump there, "Fizzles" for fire under water; `Casting._refusal` and the brain both ask it).
- `wizard.gd`: `swim_time`/`swim()`, `flying`/`fly_box`, `WizardMotion.fly(w, delta)` (the flight itself), constants `SWIM_*`, `FLY_*`. `arena.gd`: `flies()`, `fly_box()`, `_new_brain()` (World overrides them). `arena_gen.gd`: `air_rows` (the minimap's rows in the sky).
- `surface_gen.gd`: the `ocean` and `sky` biomes (`_sea_islands`, `_sea_of`, `_build_sky`, `SEA_*`, `SKY_*`); `match_state.gd` `LATER_BIOMES` deals them in after the first world.

- **The AI level wall (2026-11-15):** `scripts/brain/brain_level.gd` (the nine levels; `BrainLevel.match_level` is set by the waiting room and read by `World.new_brain`), `scripts/arena/level_wall.gd` + `level_crystal.gd` (nine crystals in the waiting room that only a person's shot lights; `Projectile._on_hit` calls `struck`), `Lab` (the wider room, the sparring partner that sleeps unless the player is in its section, the network match's level from the players' ratings). The old Easy/Normal/Hard Settings row was removed (2026-11-15). Check: `level_wall_check`. Results of the levels: `docs/ai_levels.md`.

| `Elements`, `Damage`, `Substances` (`scripts/spells/`) | the laws of the world (water and fire, wind, Barrier, kinds of blow, what clings to any body): see handoff 03, "The world has laws" |

## Hit windows (the safety after a blow), 2026-11-24
`Wizard.take_damage(amount, grace_hit, projectile, source)`. A blow with no `source` shares one window of `HURT_GRACE` (0.5 s = 30 physics frames) as before. A blow whose `source` is set (SpellTargets.hurt asks the striking node for `hit_source()`) has a window of its own: that source cannot hit that wizard again for 0.5 s, and other sources can, so a Boulder and a burn both land (Smash-style per-attack windows). **Every spell's blow names a source**, one for each cast. A `SpellEffect` is its own (`SpellEffect.hit_source`); a cast made of several of them shares the `cast_source` its recipe gives them (Firewall columns, Icicles, Stalagmite spikes), as the stones of one Hailstorm do. A spell that is no `SpellEffect` says `func hit_source() -> Object: return self` (Boulder, Eldritch Blast, Jolt, Scythe, Supernova, Fire Breath, Flaming Sphere, Flytrap, Geyser, Hemorrhage, Spore Puff, Tornado, Slam, Lodestone, Bat Swarm, Octopus, Eagle, Immortal Snail), every Fireball, Ice Spear and Pebble is its own (`Projectile._hurt_wizard`), and a Shadow Step makes one for the step (`SpellTargets.hurt`'s `source`). With no source are what is no spell's cast: creatures' blows, the world's (rocks, lava balls, avalanches, spikes). Thorns (Barbs), Bramble footfalls, Insect Plague stings and the sparks of Fireworks deliberately take no window at all (each one counts; `SpellTargets.hurt` with `grace_hit` false). Burns, lava, burning ground, gas, closing walls and Fire Breath use `grace_hit=false` and ignore windows. How often harm that goes on bites (all of those but burns, and a Firewall, Icicles, Stalagmite, Spore Puff, a fire whirl and a thundercloud's stings) is counted for each body from the moment it goes in (`HarmClock`, `scripts/terrain/harm_clock.gd`), never on a clock the harm shares: it is asked every tick, only of a body that can be harmed. A world hazard's count is by its name (`due`); a spell's is kept on its cast, `hit_source()` (`due_from`, `SpellEffect._harm_overlapping`), so its several nodes harm no faster than one. A thundercloud's bolt counts as that second's sting. The punch (`scripts/wizard/punch.gd`) starts none. `tests/scene/a/test_blow_sources.gd` guards it. A second chance gives a safety of its own (`Wizard.untouchable`, 1.5 s) that nothing lands through, whatever its source. The blink while safe follows that and the common window.

## Spell levels and copies (2026-12-13)
- `Spell.levels`, `levels_strikes`, `levels_helps`, `levels_heal`; readers `strikes_at`, `helps_at`, `heal_at`, `cost_at`, `parts_at`, `grown`, `grown_for`, `damage_line`, `heal_line`, `cost_line`, `level_lines`. Data: `data/spells/*.tres`.
- `Ledger.level(page)` (0 unknown), `set_test_level`, `version`. Copies: `Pages` (`_lay_copies_in_the_open`), `World.copies_laid`, `copy_columns`, `pages_laid`.
- Level mark: `scripts/screens/spellbook.gd` `_level_mark`; art `tools/wizard_parts/level_arrow.py` -> `art/ui/level_arrow.png`.
- Debug panel levels row: `scripts/ui/debug_panel.gd` `_levels_row`, `set_level`.
- Brain reads: `brain_attack.gd` (`harm_to`, `states_worth`, `level`), `brain_goals.gd` (`_kit_blow`, `_level_gain`), `plan_spells.gd` (`learn`, `dear_of`), `brain_hands.gd` (`_price`), `wizard_brain.gd` (`ready_to_cast`).
- Tests: `tests/scene/level_mark_test.gd` (removed 2026-12-18), `tests/unit/level_lines_test.gd` (removed 2026-12-18), `tests/unit/spell_levels_test.gd` (removed 2026-12-18), `tests/unit/brain_levels_test.gd` (removed 2026-12-18), `tests/scene/debug_levels_panel_test.gd` (removed 2026-12-18), `tests/scene/spell_levels_cast_test.gd` (removed 2026-12-18), `tests/scene/levels_pickup_test.gd` (removed 2026-12-18), `tests/scene/page_copies_world_test.gd` (removed 2026-12-18), `tests/scene/open_copies_spacing_test.gd` (removed 2026-12-18), `tests/unit/page_copies_test.gd` (removed 2026-12-18), `tests/scene/veil_rows_test.gd` (removed 2026-12-18). Tools: `tests/tools/copies_diag` (removed 2026-12-18), `turret_probe`, `level_mark_shots`, `blizzard_level_shot`, `level_words_dump`.

## Familiars (2026-12-13, docs/handoff/33_familiars.md and 33b)
- `ledger.gd`: `familiar` (the school bonded, or ""), `set_familiar`, `FAMILIAR_LEVELS` (+3 on known spells of that school).
- `pages.gd`: `FAMILIAR_ODDS` (a sealed draw leans to the reader's school 40% of the time), `_bell_names` (one bell per school, plus one, in the plan).
- `world_pages.gd`: sealed pages (`PagePickup.sealed`) are drawn from bags when read (`draw`, `choose`); `drop` lays a fallen wizard's bell (`lay_bell`).
- `arena.gd`: `bond` (host decides, `_bonded` replayed to late machines through `_bonds_done`).
- `familiar_bell.gd` (`FamiliarBell`, a `FallingPage` in group `bells`, not `pages`): bonded with Tab (`WizardHand.read_underfoot`).
- `wizard/familiar.gd` (`Familiar`): the body that follows its wizard (or a decoy); `keep_all` makes it each frame; it is in group `familiars` and `lights` for the three that glow.
- The brain: bells are sighted in `brain_explore.gd` and scored as a bond in `brain_goals.gd` (`_bond_value`) and `sky_goals.gd`.
- Tutorial: Row C, the corpse candle's bell (`Tutorial.ROW_C_BELL`).
- Tests: `tests/unit/ledger_familiar_test.gd` (removed 2026-12-18), `tests/unit/page_draw_test.gd` (removed 2026-12-18), `tests/scene/page_draw_world_test.gd` (removed 2026-12-18), `tests/scene/familiar_follow_test.gd` (removed 2026-12-18), `tests/scene/familiar_bottle_test.gd` (removed 2026-12-18), `tests/scene/veil_row_c_test.gd` (removed 2026-12-18).
