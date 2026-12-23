# Asset credits

Credits for the work of other people: every picture, font, sound, piece of music and borrowed piece of code that someone else made,
and the terms it is used under. Our own work is not listed here. Downloaded packs are not kept in the repo.
Last checked against the files in the project: 2026-12-20. The game shows the credits to players in the Library's Credits tome
(`scripts/core/credits.gd`): add a new source there too.

**Credit is required for:** The code under MIT and BSD licences at the end must keep its notices. All in-game art is now our own.

## Art from other people

None. All outside pictures (GothicVania Cemetery/Swamp/Church, Underwater Fantasy, Foxel Pixel Art Book, Kenney Particle Pack & Input Prompts, AbyssOwl Gothic Pixel UI) have been replaced.

Some of our current art replaced downloaded pictures, which stay noted here for history: the door replaced one from "LPC Animated Doors" by Lanea Zimmerman (Sharm)
(opengameart.org/content/lpc-animated-doors, CC-BY 3.0); the lectern's stand one from nikllamadev's
[Dungeon Castle pixel art pack](https://nikllamadev.itch.io/dungeon-castle-pixel-art-asset-pack-free) (CC-BY 4.0); the piranha one from "Cute Fish Sprites"
by chips8688 (https://opengameart.org/content/cute-fish-sprites, OGA-BY 3.0); the open book is ours, not Foxel's. Earlier pictures are in
`art_source/props/` and in the repository's history.

## Fonts

None from other people. Both fonts (`fonts/aetheric.fnt` and `fonts/grimoire_sans.fnt`) are drawn by `tools/make_fonts.py`.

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
| `berry_bush__eat` (`eat_01`); its `fire` and `rustle` are copies of Bramble's | [80 CC0 creature SFX](https://opengameart.org/content/80-cc0-creature-sfx) by rubberduck; Bramble's are NOX SOUND's | CC0 |
| `eagle__swoop` (a copy of Gust's whoosh), `mob_eagle__shatter` (a copy of the skeleton's `shatter_1`, from [100 CC0 SFX](https://opengameart.org/content/100-cc0-sfx)), `mob_eagle__hurt` and `__die` (`hurt_02`, `hurt_03`) | NOX SOUND and [80 CC0 creature SFX](https://opengameart.org/content/80-cc0-creature-sfx) by rubberduck | CC0 |
| `bloodhound__bark` and `__take` (`barking_01`, `barking_02`), `mob_hound__hurt` and `__die` (`hurt_04`, `hurt_05`), `mob_hound__shatter` (a copy of the skeleton's `shatter_1`) | [80 CC0 creature SFX](https://opengameart.org/content/80-cc0-creature-sfx) by rubberduck and [100 CC0 SFX](https://opengameart.org/content/100-cc0-sfx) | CC0 |
| `lodestone__whoosh` and `__turned` (copies of Pebble's), `__hit` (a copy of Pebble's rock) | As Pebble's | As Pebble's |
| `lodestone__catch` (`sfx100v2_stones_02`) | [100 CC0 SFX #2](https://opengameart.org/content/100-cc0-sfx-2) by rubberduck | CC0 |
| `lodestone__crumble` (`stones_03`), `fireworks__launch` (`spell_fire_06`), `voodoo_doll__bind` (`creature_misc_03`) | [80 CC0 RPG SFX](https://opengameart.org/content/80-cc0-rpg-sfx) by rubberduck | CC0 |
| `fireworks__burst` (`explosion`) | [100 CC0 SFX](https://opengameart.org/content/100-cc0-sfx) by rubberduck | CC0 |
| `bat_swarm__release` (`bug_04`), `__bite` (`eat_03`) | [80 CC0 creature SFX](https://opengameart.org/content/80-cc0-creature-sfx) by rubberduck | CC0 |
| `octopus__rise` (`bubble_01`), `__lash` (`splash_14`), `__melt` (`splash_01`) | [40 CC0 water / splash / slime SFX](https://opengameart.org/content/40-cc0-water-splash-slime-sfx) by rockseller | CC0 |
| `voodoo_doll__stab` (`bfh1_hit_06`) | [75 CC0 breaking / falling / hit SFX](https://opengameart.org/content/75-cc0-breaking-falling-hit-sfx) by rubberduck | CC0 |
| `slam__gather` (a copy of Gust's whoosh), `slam__toss` (a copy of Push's), `slam__land` (a copy of Stonefall's rocks), `shadow_cast__appear` (a copy of Decoy's) | As theirs: NOX SOUND and rubberduck's [80 CC0 RPG SFX](https://opengameart.org/content/80-cc0-rpg-sfx) | CC0 |
| `bond` (a wizard bonds with a familiar: `audio/familiar_bottle__bond.wav`, the file `cute_01`) | [80 CC0 creature SFX](https://opengameart.org/content/80-cc0-creature-sfx) by rubberduck, chosen by the owner 2026-12-14 | CC0 |
| `hurt_voice_*`, `jump_voice_*` | [Essentials Series](https://nox-sound-design.itch.io/essentials-series-sfx-nox-sound) by NOX SOUND (Voices Essentials) | CC0 |
| `step_*`, `land`, `land_*` (Faint's landing is a copy of one), `burn` (Firewall), `jet`, `shower`, `geyser`, `rustle`, `rise` (Raise Dead), `mud`, `wind` (Blizzard, Geyser, Headwind), `sea`, `whirl` | NOX SOUND's Essentials Series (`tools/make_nox_sounds.py`) | CC0 |
| the `fire`, `dark_whoosh`, `portal_open`, `whoosh` (Gust, Featherfall, Push) and `summon` (Insect Plague) cut by `tools/make_pack_sounds.py` | NOX SOUND's Essentials Series | CC0 |
| `ice` (arena, coating, Geyser, pond) | [Freeze spell](https://opengameart.org/content/freeze-spell-0) | CC0 |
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

`art/props/berry_bush_0.png` to `_3.png` (the Berry Bush) `art/mobs/eagle.png`, `art/mobs/hound.png` and `art/props/page_carried.png` are drawn for this game by `tools/make_prop_art.py`.

`art/fx/lodestone.png`, `rocket.png`, `firework_burst.png`, `firework_spark.png`, `bat.png` and `voodoo_doll.png` are drawn for this game by `tools/make_new_spell_art.py`, and `water_tentacle.png` and `water_pool.png` by `tools/wizard_parts/water.py`.
