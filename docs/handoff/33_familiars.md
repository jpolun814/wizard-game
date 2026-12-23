# 33. Familiars (design, 2026-12-13)

**Status:** agreed with the owner in conversation on 2026-12-13. The art is drawn. **Nothing is in the game.** Build it only after the owner has played spell levels, and before charging (`32_charging_and_levels.md`). The build steps are in `33b_familiars_build.md`.

## What it is

Hand bells lie in the world, and each familiar answers to one. Bonding with one gives a familiar: an elemental spirit of one school that follows its wizard. While it follows, every spell the wizard knows in that school is 3 levels higher, and pages the wizard picks up lean to that school. A page's spell is decided when it is picked up, not when the world is made.

It began as school weapons. The owner changed it to familiars so an unchanged weapon look wouldn't be confusing.

## The seven

| School (code id) | Spirit | Picture (`art/familiars/`) | How it moves | Gives off light |
|---|---|---|---|---|
| Pyromancy (Fire) | drake | `fire_drake.png` | floats | yes |
| Aquamagy (Water) | jelly | `water_jelly.png` | floats | no |
| Aerokinesis (Air) | sylph | `air_sylph.png` | floats | yes |
| Terramancy (Earth) | tortoise | `earth_tortoise.png` | walks | no |
| Druidry (Flora) | mandrake | `flora_mandrake.png` | walks (its picture hops) | no |
| Umbramancy (Shadow) | raven | `shadow_raven.png` | floats | no |
| Necromancy (Blood) | corpse candle | `blood_corpse_candle.png` | floats | yes |

- Salamander, undine, sylph and gnome are Paracelsus's four elemental spirits ([summary](https://en.wikipedia.org/wiki/A_Book_on_Nymphs,_Sylphs,_Pygmies,_and_Salamanders,_and_on_the_Other_Spirits)). The other three come from folklore.
- **Each school has its own creature on purpose.** `AGENTS.md` rule 7 (schools shown by outline and tint) doesn't apply; don't "fix" it.
- The owner leans cute over severe for these: they asked for the black dog and undine "a smidge cuter".
- All art is our own, drawn by `tools/make_familiar_art.py`: strips of 8 frames, 48x40 each, facing right, feet 2 px above the bottom edge. Bells are `bell_<school id in lower case>.png`, 24x30, from the same script.

## Decisions the owner made (2026-12-13)

**Bonus**
- +3 levels to every **known** spell of the familiar's school: everything a level does (strength, size where levels grow size, 2% cheaper per level). Chants don't level and aren't affected.
- The spellbook's level arrow shows the total, looking as it does now. The floating text on a page pickup shows the total too.

**Pages**
- A page's spell is decided at pickup. With a familiar, 40% of pages are from its school (owner, 2026-12-23; it was a quarter).
- **Only fallen wizards' piles are fixed in advance.** Starting pages are decided at pickup too, and each starting pile still gives one attack, one way to move, one defense and one heal.
- Lying pages are all plain: a warm parchment glow, no school color.

**Bells**
- A dark iron hand bell with a wooden handle and two bands enameled in its school's color, with a gentler glow than a page's in the same color. (Owner, 2026-12-23, #109: it replaces a corked flask, since a familiar held in a bottle of liquid made no sense.)
- 8 per world: one of each school and one more by chance. They lie like pages do, spread apart and away from pages. In the sky world they drift as pages do.
- "Press Tab to bond" over it (owner confirmed this line).
- Bonding while you have a familiar leaves the old one's bell on that spot.
- When a wizard falls, their bell lands apart from their pile of pages, so a player can choose to take it or not.

**The familiar**
- It can't be hit.
- It comes with its wizard to the next world. Unclaimed bells stay behind.
- Sneak and smoke hide it along with its wizard.
- A Decoy copies the familiar too.
- **Walkers never jump.** A walker more than about half a screen behind teleports to its wizard. It stays on solid ground: over water, lava, a jump or a vine it waits, then teleports.
- In the sky world every familiar floats beside its wizard.
- The teleport is Shadow Step's effect (swirl and spark burst at both ends), in the familiar's school color. All seven use it.
- The drake, sylph and corpse candle light their surroundings a little in dark worlds. So rivals can see by it too.

**Elsewhere**
- The waiting room and spell lab have all seven bells to try.
- The tutorial has one familiar obstacle: the corpse candle, and a row of turret bolts that only its +3 lets the Crimson Veil stop.
- Sounds: only teleport (Shadow Step's whoosh) and one soft chime for bonding.

## Choices made while writing the plan (not asked; tell the owner when building)

- Who has which familiar is kept in the `Ledger`, so every place that asks a spell's level gets the +3 with no other change.
- Gate openers are not placed apart: they stay in the world's bag of pages, so one can't be found by its color and could be among the last read. **The owner confirmed this (2026-12-13): leave it to chance.**
- A walker steps up a rise of one tile (32 px). That is walking, not jumping.
- Waiting room bells never run out.
- If a page and a bell are both in reach, Tab reads the page first.

## Why (and what to watch)

Familiars give builds a direction and give players something to find besides pages. The measured problem in `32_charging_and_levels.md` section 1 was one spell carrying most casts; more school focus could deepen it. Measure the top spell's share with and without familiars before pushing this further.

## References for the builder

- Drawing without replacement from a bag: [Red Blob Games, loot drops](https://www.redblobgames.com/articles/probability/loot-drops.org).
- A follower in Godot: [KidsCanCode, pet following](https://kidscancode.org/godot_recipes/4.x/ai/pet_following/index.html) (a `CharacterBody2D` that heads for a point by its owner).
- Teleporting followers, with `reset_physics_interpolation()` after the move: [Godot forum thread](https://forum.godotengine.org/t/safely-teleport-two-things-without-colliding/142304).

These are search results, not official documentation. Check against the Godot docs.
