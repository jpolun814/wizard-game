# Choosing spells from the spells' own numbers (started 2026-11-24)

The owner's rule: the AI's weights come from concrete numbers about the spells (damage, cost, speed, how long, how far), not from figures measured in old AI-versus-AI games or picked by hand, so that when a spell's number changes (a higher stamina cost) the AI follows with no new measuring.

## Where the numbers are read

- `Spell` (the `.tres` files in `data/spells/`) carries each spell's figures. Attacks are valued from `Spell.strikes` (`AttackModel`, `scripts/brain/brain_attack.gd`), and what a spell does for its caster or in the world from `Spell.helps` (`scripts/brain/brain_self.gd`). The terms are in chapter 24, how a change is measured in chapter 25.
- `SpellFacts` (`scripts/spells/spell_facts.gd`) reads a heal line and works out what a heal leaves a wizard with after the burn it may set (Cauterize).
- Figures measured about people, from the owner's own matches (`tools/measure_people.py`, 2026-11-24): from a shot coming within 400 px to a turn or a jump, median 0.88 s (quartiles 0.52 to 1.37); shots at an AI wizard landed 49% moving and 66% standing (1,745 shots), at the owner 16% and 23% (503 shots).
- The numbers in the data can drift from the constants in the effect scripts: no test checks this in general.
- Insect Plague (#410) is the exception: its `damage` and `strikes.harm` are what a wizard standing still in it was measured to lose (3.4 a second with 4 insects, about 0.75 more for each further one; `strikes.harm` 2.27 is 3.44 a second times the 0.66 s of `every`; `damage_figure.every` 1.33 is 1 / 0.75, so that a level's one more insect puts 0.75 on the page's figure), and `tests/scene/a/test_plague_thorns_and_spores.gd` fails when the data and the swarm part. Change the insects' paths, their picture or their number and both figures are to be measured again.
- Ways over a gap, a wall or a pit are worked out by the planner (chapter 23).

## What else a wizard needs to know, by kind of spell (the investigation)

Of the 75 spells only 27 deal damage. The rest need other numbers.

| Kind | Spells | Numbers it needs | Used for |
|---|---|---|---|
| Attack, instant | Eldritch Blast, Jolt, Scythe, Thorn Whip, Hemorrhage | damage, reach, cost, warning | EV per cost; built |
| Attack, thrown | Ignite, Frostbolt, Barbs, Pebble, Flaming Sphere | damage, speed, pellets, spread, span of the burn | EV per cost; built |
| Attack, placed or lingering | Spark, Stonefall, Stalagmite, Firewall, Fire Breath, Spore Puff, Insect Plague, Geyser, Icicles, Hailstorm, Supernova | damage, warning, span, area (radius), how long it lasts | EV per cost; most built, the last six still need `damage` made numeric, a `radius` and a hit rate |
| Control | Ice Prison, Faint, Blizzard, Frostbolt's slow, Mudslide, Bramble, Silence, Thunderclap, Fight or Flight, Vacuum, Tornado | seconds the rival is held or slowed, slow share, radius, warning, cost | worth = seconds held x the damage rate the wizard could deal in them x chance, over cost |
| Defense | Barrier, Crimson Veil, Obsidian Armor, Decoy, Golem, Sneak, Headwind, Featherfall | seconds it lasts, how many blows or how much damage it takes, share of damage removed, radius, cost | worth = incoming damage rate the wizard is under (from shots in flight and rivals in range) x share removed x seconds, over cost |
| Healing | Cauterize, Breathe, Mud Mask, Healing Spring, the chants | max stamina given, over how many seconds, what ends it (a blow, moving), cost, how fast it can be used (`Mending.CAP`) | worth = stamina healed per second of exposure and per point paid, against how worn the wizard is |
| Movement and pathfinding | Rocket Jump, Updraft, Liana, Frost Bridge, Lily Pads, Stone Wall, Sinkhole, Shadow Step, Tide Surf, Push | height lifted (px), distance covered (px), how long it lasts, whether it needs ground or water, cost | which spell held covers this gap or this wall, by comparing the obstacle's measure (gap width, wall height, pit depth) with the spell's (the planner, chapter 23) |
| Light and sight | Flare, Glowcap, Moonbeam, Dancing Lights, Eclipse, Hunter's Mark, Sneak | light radius, seconds, cost | the brain asks for light when it is dark; the cheapest light that lasts the longest wins |
| Summons | Raise Dead (50 hp), Immortal Snail, Golem, Mirage, Decoy | health, damage rate, seconds, cost | worth = what the summon does over its life, over cost |
