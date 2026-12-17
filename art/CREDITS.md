# Asset credits

Where every picture, font, sound, piece of music and borrowed piece of code comes from, and what its terms are. CC0 assets need no
credit, but are listed anyway so you always know where a file came from. Downloaded packs are not kept in the repo.
Last checked against the files in the project: 2026-11-29. The game shows the credits to players in the Library's Credits tome
(`scripts/core/credits.gd`): add a new source there too.

**Credit is required for:** Underwater Fantasy by ansimuz (CC-BY 3.0, the ocean's backdrops) and, for a commercial release,
AbyssOwl (the interface skin). The code under MIT and BSD licences at the end must keep its notices.

## Art from other people

| Where in the project | Source | License |
|---|---|---|
| `art/tiles/cemetery.png`, `art/backgrounds/cemetery/` | [GothicVania Cemetery](https://ansimuz.itch.io/gothicvania-cemetery) by ansimuz | CC0 1.0 |
| `art/tiles/swamp.png`, `art/backgrounds/swamp/` | [GothicVania Swamp](https://opengameart.org/content/gotthicvania-swamp) by ansimuz | CC0 1.0 |
| `art/tiles/church.png`, `stone.png`, `ice.png`, `art/backgrounds/church/`, `art/props/ice_fill.png` (some recoloured) | [GothicVania Church](https://opengameart.org/content/gothicvania-church-pack) by ansimuz | CC0 1.0 |
| `art/tiles/snow.png`, `art/backgrounds/tundra/`, `art/backgrounds/ashlands/`, `art/backgrounds/mountains/sky.png` | recoloured from the Cemetery and Church art by ansimuz (`tools/prepare_biome_backdrops.py`) | CC0 1.0 |
| `art/tiles/ash.png` | the Cemetery tiles by ansimuz, turned to ember crust over basalt (`tools/prepare_ash_tiles.py`) | CC0 1.0 |
| `art/tiles/castle_brick.png` | made in the colours of the Church hall's stonework (`tools/prepare_castle_brick.py`) | CC0 1.0 |
| `art/backgrounds/ocean/far.png`, `sand.png`, `rocks.png`, `weeds.png` (darkened toward teal, `tools/prepare_ocean_art.py`) | [Underwater Fantasy](https://opengameart.org/content/underwater-fantasy) by ansimuz. Credit: "Underwater Fantasy by ansimuz" | CC-BY 3.0 |
| `art/props/page.png` and the strips made from it, `page_flutter`, `page_rustle`, `page_tumble`, `page_tumble_small` | cut from [Pixel Art Book](https://foxeldev.itch.io/pixelbooks) by Foxel Games | CC0 1.0 |
| `art/particles/*.png`, and `art/particles_px/` (the same cut to chunky pixels by `tools/pixelate_particles.py`), except the files `tools/make_particles.py` draws (`circle_01`, `circle_02`, `circle_03`, `circle_05`, `dirt_01`, `dirt_02`, `flame_05`, `flare_01`, `light_01`, `magic_02`, `scorch_02`, `smoke_01`, `spark_01`, `trace_01`, `smoke_02`, `smoke_07`, `twirl_01`, `twirl_02`, `star_04`, `spark_04`, `smoke_04`, `slash_01` in `art/particles_px/`, and `smoke_01`, `smoke_04`, `slash_01` in `art/particles/`); `rain_streak.png` in both is our own (`tools/prepare_rain.py`) | [Kenney – Particle Pack](https://kenney.nl/assets/particle-pack) | CC0 1.0 |
| `art/ui/mouse/` (the plain mouse, and the lit part of its left, right and scroll versions as masks) | [Input Prompts](https://kenney.nl/assets/input-prompts) by Kenney | CC0 1.0 |

## Files credited by path

Each picture below is named by its path, so the credits check can find it. Our own pictures are drawn by the script named (run it again to rebuild the picture).

| Where in the project | Made by or from | License |
|---|---|---|
| `art/backgrounds/mountains/near.png` | `tools/make_mountain_ranges.py` | our own: drawn for the game by the script named |
| `art/backgrounds/ocean/*` | [Underwater Fantasy](https://opengameart.org/content/underwater-fantasy) by ansimuz (darkened by `tools/prepare_ocean_art.py`) | CC-BY 3.0 |
| `art/familiars/air_sylph.png` | `tools/make_familiar_art.py` | our own: drawn for the game by the script named |
| `art/familiars/blood_corpse_candle.png` | `tools/make_familiar_art.py` | our own: drawn for the game by the script named |
| `art/familiars/bottle_air.png` | `tools/make_familiar_art.py` | our own: drawn for the game by the script named |
| `art/familiars/bottle_blood.png` | `tools/make_familiar_art.py` | our own: drawn for the game by the script named |
| `art/familiars/bottle_earth.png` | `tools/make_familiar_art.py` | our own: drawn for the game by the script named |
| `art/familiars/bottle_fire.png` | `tools/make_familiar_art.py` | our own: drawn for the game by the script named |
| `art/familiars/bottle_flora.png` | `tools/make_familiar_art.py` | our own: drawn for the game by the script named |
| `art/familiars/bottle_shadow.png` | `tools/make_familiar_art.py` | our own: drawn for the game by the script named |
| `art/familiars/bottle_water.png` | `tools/make_familiar_art.py` | our own: drawn for the game by the script named |
| `art/familiars/earth_gnome.png` | `tools/make_familiar_art.py` | our own: drawn for the game by the script named |
| `art/familiars/fire_salamander.png` | `tools/make_familiar_art.py` | our own: drawn for the game by the script named |
| `art/familiars/flora_mandrake.png` | `tools/make_familiar_art.py` | our own: drawn for the game by the script named |
| `art/familiars/shadow_black_dog.png` | `tools/make_familiar_art.py` | our own: drawn for the game by the script named |
| `art/familiars/water_undine.png` | `tools/make_familiar_art.py` | our own: drawn for the game by the script named |
| `art/fx/beam_segments.png` | `tools/make_bolt_art.py` | our own: drawn for the game by the script named |
| `art/fx/blast_ring.png` | `tools/make_effect_art.py` | our own: drawn for the game by the script named |
| `art/fx/blast_small.png` | `tools/make_effect_art.py` | our own: drawn for the game by the script named |
| `art/fx/bubbles.png` | `tools/make_effect_art.py` | our own: drawn for the game by the script named |
| `art/fx/cracks.png` | `tools/wizard_parts/cracks.py` | our own: drawn for the game by the script named |
| `art/fx/dark_orb_*` | `tools/make_effect_art.py` | our own: drawn for the game by the script named |
| `art/fx/ember.png` | `tools/make_effect_art.py` | our own: drawn for the game by the script named |
| `art/fx/feathers.png` | `tools/wizard_parts/feathers.py` | our own: drawn for the game by the script named |
| `art/fx/fireball.png` | `tools/make_effect_art.py` | our own: drawn for the game by the script named |
| `art/fx/hailstone.png` | `tools/make_shot_art.py` | our own: drawn for the game by the script named |
| `art/fx/hex_mark.png` | `tools/make_marks.py` | our own: drawn for the game by the script named |
| `art/fx/ice_burst_*` | `tools/make_effect_art.py` | our own: drawn for the game by the script named |
| `art/fx/ice_shard*.png` | `tools/make_spell_art.py` | our own: drawn for the game by the script named |
| `art/fx/insect.png` | `tools/make_shot_art.py` | our own: drawn for the game by the script named |
| `art/fx/laser_bolt.png` | `tools/make_effect_art.py` | our own: drawn for the game by the script named |
| `art/fx/lightning_*` | `tools/make_effect_art.py` | our own: drawn for the game by the script named |
| `art/fx/magic_bolt.png` | `tools/make_effect_art.py` | our own: drawn for the game by the script named |
| `art/fx/moon_beam.png` | `tools/make_marks.py` | our own: drawn for the game by the script named |
| `art/fx/pebble.png`, `art/fx/pebble_x2.png` | `tools/make_shot_art.py` | our own: drawn for the game by the script named |
| `art/fx/question_mark.png` | `tools/make_marks.py` | our own: drawn for the game by the script named |
| `art/fx/ring.png` | `tools/make_effect_art.py` | our own: drawn for the game by the script named |
| `art/fx/scythe.png` | `tools/make_scythe.py` | our own: drawn for the game by the script named |
| `art/fx/shield.png` | `tools/make_effect_art.py` | our own: drawn for the game by the script named |
| `art/fx/vortex.png` | `tools/make_effect_art.py` | our own: drawn for the game by the script named |
| `art/fx/water_*.png` | `tools/wizard_parts/water.py` | our own: drawn for the game by the script named |
| `art/fx/wind_bolt.png` | `tools/make_effect_art.py` | our own: drawn for the game by the script named |
| `art/mobs/giant/*` | `tools/wizard_parts/giant.py` | our own: drawn for the game by the script named |
| `art/mobs/goblin/*` | `tools/wizard_parts/goblin.py` | our own: drawn for the game by the script named |
| `art/mobs/knight/*` | `tools/wizard_parts/knight.py` | our own: drawn for the game by the script named |
| `art/mobs/sentinel/*` | `tools/wizard_parts/sentinel.py` | our own: drawn for the game by the script named |
| `art/particles_px/circle_01.png`, `circle_02.png`, `circle_03.png`, `dirt_01.png`, `dirt_02.png`, `flame_05.png`, `flare_01.png`, `light_01.png`, `magic_02.png`, `scorch_02.png`, `spark_01.png`, `trace_01.png`, `smoke_02.png`, `smoke_07.png`, `twirl_01.png`, `twirl_02.png` (drawn on the 32 grid or cut by `pixel_cut` from the gradient stops in `tools/particle_glows.json`); `art/particles_px/circle_05.png`, `smoke_01.png`, `star_04.png`, `spark_04.png`, `smoke_04.png`, `slash_01.png`; `art/particles/smoke_01.png`, `smoke_04.png`, `slash_01.png` | `tools/make_particles.py` | our own: drawn for the game by the script named |
| `art/particles/circle_05.tres` | `tools/make_soft_glows.gd` | our own: made by the engine as a radial gradient by the script named |
| `art/particles/light_01.tres` | `tools/make_soft_glows.gd` | our own: made by the engine as a radial gradient by the script named |
| `art/particles/circle_03.tres` | `tools/make_soft_glows.gd` | our own: made by the engine as a radial gradient by the script named |
| `art/props/bird_*` | `tools/prepare_biome_critters.py` | our own: drawn for the game by the script named |
| `art/props/bramble_*` | `tools/wizard_parts/props.py` | our own: drawn for the game by the script named |
| `art/props/cloud_*` | `tools/wizard_parts/props.py` | our own: drawn for the game by the script named |
| `art/props/crypt_pillar.png` | `tools/wizard_parts/scenery.py` | our own: drawn for the game by the script named |
| `art/props/crystal_*` | `tools/prepare_biome_critters.py` | our own: drawn for the game by the script named |
| `art/props/door.png` | `tools/wizard_parts/props.py` | our own: drawn for the game by the script named |
| `art/props/dusk_vine.png` | `tools/wizard_parts/props.py` | our own: drawn for the game by the script named |
| `art/props/flytrap.png` | `tools/wizard_parts/props.py` | our own: drawn for the game by the script named |
| `art/props/gargoyle.png` | `tools/wizard_parts/scenery.py` | our own: drawn for the game by the script named |
| `art/props/hammer.png` | `tools/make_prop_art.py` | our own: drawn for the game by the script named |
| `art/props/jungle_vine.png` | `tools/wizard_parts/props.py` | our own: drawn for the game by the script named |
| `art/props/kelp.png` | `tools/wizard_parts/props.py` | our own: drawn for the game by the script named |
| `art/props/lectern_*` | `tools/wizard_parts/props.py` | our own: drawn for the game by the script named |
| `art/props/lily_pad.png` | `tools/wizard_parts/props.py` | our own: drawn for the game by the script named |
| `art/props/magic_mirror.png` | `tools/make_prop_art.py` | our own: drawn for the game by the script named |
| `art/props/page_*` | [Pixel Art Book](https://foxeldev.itch.io/pixelbooks) by Foxel Games | CC0 1.0 |
| `art/props/plank.png` | `tools/wizard_parts/props.py` | our own: drawn for the game by the script named |
| `art/props/quicksand.png` | `tools/wizard_parts/props.py` | our own: drawn for the game by the script named |
| `art/props/rock_spike_*` | `tools/wizard_parts/props.py` | our own: drawn for the game by the script named |
| `art/props/shipwreck*` | `tools/wizard_parts/props.py` | our own: drawn for the game by the script named |
| `art/props/spellbook.png` | `tools/wizard_parts/props.py` | our own: drawn for the game by the script named |
| `art/CREDITS.md` | this list (text, not a picture) | none |
| `art/aseprite/Sprite-0001.aseprite` | the owner's own (an Aseprite file, not used by the game) | the owner's own |
| `art/tiles/ice.png` | [GothicVania Church](https://opengameart.org/content/gothicvania-church-pack) by ansimuz | CC0 1.0 |
| `art/tiles/lip_*` | `tools/prepare_earth.py` | our own: drawn for the game by the script named |
| `art/tiles/stone.png` | [GothicVania Church](https://opengameart.org/content/gothicvania-church-pack) by ansimuz | CC0 1.0 |
| `art/ui/book_frame.png` | `tools/make_book_art.py` | our own: drawn for the game by the script named |
| `art/ui/level_arrow.png` | `tools/wizard_parts/level_arrow.py` | our own: drawn for the game by the script named |
| `art/ui/skins/gothic/*` | [Gothic Pixel UI](https://abyssowl.itch.io/gothic-pixel-ui) by AbyssOwl (free version, cut by `tools/build_ui_skin.py`) | free: commercial and non-commercial use; credit to AbyssOwl required for commercial projects |
| `art/ui/wand_turns.png` | `tools/make_prop_art.py` (baked from `art/ui/wand_cursor.png`) | our own: drawn for the game by the script named |

## Fonts

| File | Font | License |
|---|---|---|
| `fonts/Jersey15-Regular.ttf` (HUD, damage numbers) | [Jersey 15](https://fonts.google.com/specimen/Jersey+15) by The Soft Type Project (scfried) | OFL 1.1 (`fonts/OFL-Jersey15.txt`) |
| `fonts/OldeTome.ttf` (titles, spell names, headings) | [Olde Tome](https://ladyliefy.itch.io/olde-tome) by LadyLiefy | free to use, pay-what-you-want (the itch.io page names no licence; the owner downloaded it from there) |
| `fonts/Jacquard24-Regular.ttf` (titles) | [Jacquard 24](https://fonts.google.com/specimen/Jacquard+24) by The Soft Type Project (scfried) | OFL 1.1 (`fonts/OFL-Jacquard24.txt`) |

## Interface skin (art/ui/skins/gothic/, cut by tools/build_ui_skin.py; the game's theme is ui/theme_gothic.tres)

[Gothic Pixel UI](https://abyssowl.itch.io/gothic-pixel-ui) (free version) by AbyssOwl. Commercial and non-commercial use; edits allowed; **credit to AbyssOwl required for commercial projects**; no resale; not to be used to train AI; no generative AI. Redistribution is not addressed beyond the ban on resale.

Used as pieces cut from the pack: the gold ornate plaque (buttons and the stamina bar), the plain gold frame tile (panels, dropdowns, text fields), the corner bracket, the check toggles and the slider handle. The empty insides of its frames are filled with the game's own dark ink, and hover and pressed looks are made by brightening and darkening.

## Our own art

Drawn for the game by scripts in `tools/` (run the script again to rebuild the picture). No outside art unless the line says so.

| What | Made by |
|---|---|
| `art/parts/` (the wizards: skin, outfit, hair, beard, hat, weapon, the magic layer and their animations) | generated procedurally by an agent under the owner's close watch; the generator is in `wizard-azure/creator`, outside this repo; `tools/wizard_parts/atlas.py` and `tools/make_part_frames.gd` make the atlases. Only the style was matched to a downloaded wizard the game no longer has |
| `art/mobs/skeleton`, `knight`, `giant`, `goblin`, `sentinel`, and `art/chars/bear` (not in the repository; the pipeline draws them) | `tools/wizard_parts/` (`skeleton.py`, `knight.py`, `giant.py`, `goblin.py`, `sentinel.py`, `bear.py`) |
| `art/mobs/golem` | `tools/wizard_parts/golem.py` |
| `art/mobs/snail`, `art/mobs/piranha_small` | `tools/wizard_parts/props.py` |
| Spell and creature effects: `art/fx/fire_<height>`, `fire_wall`, `fireball`, `ember`, `magic_bolt`, `laser_bolt`, `blast_ring`, `blast_small`, `dark_orb_*`, `wind_bolt`, `shield`, `vortex`, `ring`, `lightning_*`, `ice_burst_*`, `bubbles` | `tools/make_effect_art.py` |
| `art/fx/fire_bolt`, `art/fx/fire_bolt_hit`, `art/fx/fire_bolt_x2`, `art/fx/fire_bolt_hit_x2`, `art/fx/fire_jet_3` to `_6`, `fire_jet_hit`, `ice_shard`, `ice_shard_hit` | `tools/make_spell_art.py` |
| `art/fx/tornado`; `art/fx/portal_purple`; `art/fx/sun`, `art/fx/sun_x2`, `art/fx/sun_big` (the Flaming Sphere, Supernova) | `tools/make_tornado_art.py`; `tools/make_portal_art.py`; `tools/make_sun_art.py` |
| `art/fx/thorn`, `pebble`, `hailstone`, `insect`; `hex_mark`, `question_mark`, `moon_beam`; `scythe` | `tools/make_shot_art.py`; `tools/make_marks.py`; `tools/make_scythe.py` |
| `art/fx/bolt_segments`, `beam_segments` (Jolt, Eldritch Blast); `water_stream`, `water_mound` | `tools/make_bolt_art.py`; `tools/wizard_parts/water.py` |
| `art/fx/status_icons`, `feathers`, `cracks` | `tools/wizard_parts/status_icons.py`, `feathers.py`, `cracks.py` |
| `art/props/great_oak*`, `jungle_vine`, `dusk_vine`, `flytrap`, `bramble_*`, `cloud_*`, `kelp`, `door`, `lectern_stand`, `lectern_plaque`, `spellbook`, `lily_pad`, `plank`, `quicksand`, `rock_spike_*`, `shipwreck*`; `art/tiles/podium_marble.png`; `art/backgrounds/ocean/wrecks_*` | `tools/wizard_parts/props.py` |
| `art/props/glowcap`, `hammer`, `magic_mirror`; `art/ui/wand_cursor.png` and `wand_turns.png` (baked from it) | `tools/make_prop_art.py` |
| The graveyard's stonework: `art/props/grave_*`, `gargoyle`, `crypt_pillar` | `tools/wizard_parts/scenery.py` |
| `art/props/healing_spring` | `tools/spring_art.py` |
| `art/props/bat_*`, `bird_*`, `crystal_*` | `tools/prepare_biome_critters.py` |
| `art/ui/book.png`, `book_frame.png`; `art/ui/library/` | `tools/make_book_art.py`; `tools/make_library_art.py` |
| `art/backgrounds/mountains/far.png`, `near.png` | `tools/make_mountain_ranges.py` |
| `art/tiles/earth_*`, `lip_*` | `tools/prepare_earth.py` |
| `art/aseprite/plaque.aseprite`; `art_source/enemies/` and `art/wizard_parts/` (no longer drawn by the game) | the owner's own art |

Some of these replaced downloaded pictures, which stay credited here: the door replaced one from "LPC Animated Doors" by Lanea Zimmerman (Sharm)
(opengameart.org/content/lpc-animated-doors, CC-BY 3.0); the lectern's stand one from nikllamadev's
[Dungeon Castle pixel art pack](https://nikllamadev.itch.io/dungeon-castle-pixel-art-asset-pack-free) (CC-BY 4.0); the piranha one from "Cute Fish Sprites"
by chips8688 (https://opengameart.org/content/cute-fish-sprites, OGA-BY 3.0); the open book one from Foxel Games (CC0). Earlier pictures are in
`art_source/props/` and in the repository's history.

## Music (music/, made by tools/make_music.py from each pack's loop versions)

All human-made (the owner's rule: no AI music). Chosen by the owner, 2026-11-20.

| File | Track | Source | Terms |
|---|---|---|---|
| `invincibility.ogg`, `intro_adventurous.ogg`, `boss.ogg` | Invincibility, Intro Adventurous, Boss | [Free Epic Fantasy Music Pack](https://francesco-pirrone.itch.io/free-epic-fantasy-music-pack-for-action-platformers-and-rpgs) by Francesco Pirrone | Free for any project, commercial included; no credit required (given gladly). He keeps the performing rights, and the tracks are registered for Content ID on YouTube, Meta and TikTok: a video of the game may be claimed, and he asks to be contacted to clear it. No AI training or AI-made versions of the tracks. |
| `shadowforge_convergence.ogg`, `dread_march.ogg`, `veil_of_eternal_nightfall.ogg` | Shadowforge Convergence, Dread March, Veil of Eternal Nightfall (loop versions) | [Free 6 Dark Fantasy Boss Battle Tracks](https://alkakrab.itch.io/6-dark-fantasy-boss-battle-tracks) by alkakrab | alkakrab's Music License Agreement (in the download): royalty-free, commercial use allowed, credit appreciated, not required. No passing on or reselling the files as they are, no remixing; **use in an open-source game needs his permission** (alkakrab04@gmail.com) |
| `beyond_mist.ogg` | Beyond Mist (Full Loop) | [Free 12 Fairytale Magical Fantasy Tracks](https://alkakrab.itch.io/free-12-magical-fantasy-tracks-music-pack-no-ai) by alkakrab | The same agreement |
| `battle_track.ogg` | Battle Track | [Free Fantasy Music Pack (Feather Falling)](https://tommusic.itch.io/fantasy-music-pack-for-rpg-platformer) by TomMusic | Royalty-free, commercial or otherwise; credit appreciated, not required; the files may not be resold or passed on as files |

## Sound

A file is `audio/<owner>__<event>_<n>`; the names below are events, with the owner where only one's file is meant.

| Events | Source | License |
|---|---|---|
| `hurt_wizard` (intro), `shoot` (creatures) | [Kenney – New Platformer Pack](https://kenney.nl/assets/new-platformer-pack) | CC0 1.0 |
| `heartbeat` | [Heartbeat sounds](https://opengameart.org/content/heartbeat-sounds) by estevinho (`heartbeat_slow_0`) | CC0 |
| `blood`, `chomp` | [40 CC0 water / splash / slime SFX](https://opengameart.org/content/40-cc0-water-splash-slime-sfx) by rockseller (`slime_05`, `slime_12`) | CC0 |
| `glass`, `jaw_snap` | [75 CC0 breaking / falling / hit SFX](https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx) by rubberduck (`glass_breaking_01`, `hit_03`) | CC0 |
| `barrier`, `rumble` | [Kenney – Sci-fi Sounds](https://kenney.nl/assets/sci-fi-sounds) | CC0 1.0 |
| `click` | [Kenney – Interface Sounds](https://kenney.nl/assets/interface-sounds) | CC0 1.0 |
| `book_open`, `book_close`, `page` | [Kenney – RPG Audio](https://kenney.nl/assets/rpg-audio) | CC0 1.0 |
| `summon` (creatures, epilogue) | [Magic spell SFX](https://opengameart.org/content/magic-spell-sfx) by JaggedStone | CC0 |
| `mend` (the heals and healing chants: `magical_1`, `tools/make_heal_sounds.py`) | [Magic spell SFX](https://opengameart.org/content/magic-spell-sfx) by JaggedStone | CC0 |
| `cast` (Ignite), `fire` (Ignite, Smoke Screen), `rocks` (creatures and most stone things), `blow`, `blow_last` (the epilogue's blows: `stones_01`, per `tools/prepare_art.py`), `die` (one of the two) | [80 CC0 RPG SFX](https://opengameart.org/content/80-cc0-rpg-sfx) by rubberduck | CC0 |
| `hurt`, `die` (the other) | [80 CC0 creature SFX](https://opengameart.org/content/80-cc0-creature-sfx) by rubberduck | CC0 |
| `bond` (a wizard bonds with a familiar: `audio/familiar_bottle__bond.wav`, the file `cute_01`) | [80 CC0 creature SFX](https://opengameart.org/content/80-cc0-creature-sfx) by rubberduck, chosen by the owner 2026-12-14 | CC0 |
| `hurt_voice_*`, `jump_voice_*` | [Essentials Series](https://nox-sound-design.itch.io/essentials-series-sfx-nox-sound) by NOX SOUND (Voices Essentials) | CC0 |
| `step_*`, `land`, `land_*` (Faint's landing is a copy of one), `burn` (Firewall), `jet`, `shower`, `geyser`, `rustle`, `rise` (Raise Dead), `mud`, `wind` (Blizzard, Geyser, Headwind), `sea`, `whirl` | NOX SOUND's Essentials Series (`tools/make_nox_sounds.py`) | CC0 |
| the `fire`, `dark_whoosh`, `portal_open`, `whoosh` (Gust, Featherfall, Push) and `summon` (Insect Plague) cut by `tools/make_pack_sounds.py` | NOX SOUND's Essentials Series | CC0 |
| `ice` (arena, coating, Geyser, ice plug, pond) | [Freeze spell](https://opengameart.org/content/freeze-spell-0) | CC0 |
| `shatter` (Frostbolt, Hailstorm, creatures), `explosion`, `misfire`, `game_over` | [100 CC0 SFX](https://opengameart.org/content/100-cc0-sfx) by rubberduck | CC0 |
| `thunder` | [100 CC0 SFX #2](https://opengameart.org/content/100-cc0-sfx-2) by rubberduck | CC0 |
| `volcano` | [Fireball 1](https://opengameart.org/content/fireball-1) (Julien Matthey) | CC0 |
| `steam` (`quench`) | rubberduck's 100 CC0 SFX (`sfx100v2_misc_02`) | CC0 |
| `shatter` (Ice Prison, ice blocks and plugs) | `glass_breaking_01..03` from [75 CC0 breaking / falling / hit SFX](https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx) by rubberduck | CC0 |
| `wind` (Lily Pads, `splash_14`), `summon` (Wild Shape, `creature_roar_02`), `dark_whoosh` (Decoy, `sfx100v2_misc_37`) | rubberduck's CC0 OpenGameArt packs | CC0 |
| `punch` (`swing`, `hit`) | The 400 Sounds Pack; licence confirmed good to use by the owner, 2026-11-24 | owner-approved |
| `whoosh`, `turned`, `swing` (Scythe), a Flare's `fire`, `twinkle` (Dancing Lights), `dark_whoosh` (Moonbeam) | The 400 Sounds Pack; author and licence not recorded | owner-approved, 2026-11-20 |
| `rocks` (Stone Wall), `barrage` (Hailstorm), `cast` (Frostbolt), `shatter` (Icicles), `ice` (Ice Prison) | [Free Fantasy SFX Pack](https://tommusic.itch.io/) by TomMusic; its readme gives no licence terms | owner-approved, 2026-11-20 |
| `dark_whoosh` (Shadow Step, Eclipse), `summon` (Immortal Snail; the wizard arriving), `portal_enter` | Horror SFX Free; author and licence not recorded | owner-approved, 2026-11-20 |
| `wind` (Spore Puff, `human_breathe_out`) | 96 Extra SFX; author and licence not recorded | owner-approved, 2026-11-20 |
| `fade` (a wizard fading from sight) | `sfx100v2_misc_37` from [100 CC0 SFX #2](https://opengameart.org/content/100-cc0-sfx-2) by rubberduck, cut by `tools/make_fade_sound.py` | CC0 |

### Mixed sounds

`tools/make_sounds.py` builds these by layering or cutting recordings; nothing is synthesized.

| Event | Made from |
|---|---|
| `spark`, `zap` (lightning) | the thunder from 100 CC0 SFX #2, from its first crack |
| `whoosh` (Geyser) | a dropped bag and a thrown coat from NOX SOUND's sample pack (CC0), and an air rush from 100 CC0 SFX #2 |
| `blink` (teleport zip) | `teleport` from the Electricity Game Sound Pack by faxcorp (CC0), and an air rush from 100 CC0 SFX #2 |
| `blast` (Eldritch Blast) | `hit` from the Electricity Game Sound Pack by faxcorp (CC0), used as it is |
| `breath` (Fire Breath, Rocket Jump) | `thrusterFire_003` from Kenney – Sci-fi Sounds, and a burst from [Fire Staff Sound Effects](https://opengameart.org/content/fire-staff-sound-effects) by LEGIT Audio (CC0) |
| `chant` | a phrase cut from [Chant](https://opengameart.org/content/chant) by christislord (CC0) |

## Code from other people

| Where | Source | License |
|---|---|---|
| `scripts/gesture/q_recognizer.gd` | the [$Q recognizer](https://depts.washington.edu/acelab/proj/dollar/qdollar.html) by Magrofuoco, Wobbrock, Vatavu and Anthony, ported to GDScript | New BSD (the notice is in the file) |
| `addons/gdUnit4/` (tests only) | gdUnit4 by Mike Schulze | MIT (`addons/gdUnit4/LICENSE`) |
| the game engine | [Godot](https://godotengine.org/license/) | MIT (a game built with it must carry its notice) |
