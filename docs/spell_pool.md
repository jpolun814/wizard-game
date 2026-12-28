# Spell pool (design record)

> **Record:** historical design list (the game has grown past 32 spells). Trust `data/spells/*.tres` for every spell now in the game.

The design of the schools and spells: what each is, its buttons, the gates it answers, how spells meet, and the balance pass. Every spell is built and can be tried
in the waiting room (`scenes/lab.tscn`); the `Spell` resources in `res://data/spells/` hold the numbers that are in the game, so where this file and they differ, they are right.

## Schools and buttons

Six schools in the style of the four elements, plus Shadow and Flora. One button combination per school, so a
shape only has to be distinct within its own school.

| Buttons | School | Colour | Identity |
|---|---|---|---|
| Left | Fire | orange `#ff6a2a` | burning, heat, lightning, light and smoke |
| Right | Water | cyan `#7fd8ff` | ice, slowing, dousing, floods |
| Middle | Air | pale silver | pushing, deflecting, shields, wind |
| Left + Right | Earth | brown `#b8864a` | stone, ground, weight, terrain |
| Left + Middle | Flora | green | growing, trapping, climbing, living light (all flammable) |
| Right + Middle | Shadow | purple `#7a5aa0` | sight, decoys, curses, gravity |
| Left + Right + Middle | Blood | crimson `#c4162f` | spells paid for in **maximum** stamina, so they hit harder than the rest; only healing brings the maximum back |

Spark stays lightning-yellow even though it is a Fire spell. Healing is a ritual, never a spell.

Wind Wall (the old Force Wall) is merged into Gust.

Changes from today: Earth moves from Left + Middle to Left + Right. Ice becomes Water. Force becomes Air.
Storm is gone: Spark joins Fire, Tornado and Blink go to Air and Shadow, Storm Cloud is cut.

## The pool (32 spells)

Stamina is a range: a clean, quick cast pays the low number and a sloppy or slow one the high number. Mastery
lowers the whole window (see the main design doc). All numbers are provisional.

### Fire (Left)

| Spell | Shape | Pictures | Counter | Tags | Stamina |
|---|---|---|---|---|---|
| Ignite | straight flick, any angle but vertical | a thrown fireball | dodge, Barrier, Gust | burn growth | 8-16 |
| Firewall | vertical line | a wall of flame; passable but burns | walk round | burn growth | 10-22 |
| Fire Breath | cone, `<` | a flamethrower | stone and ice stop it, Barrier | burn growth | 9-18 |
| Smoke Screen | wavy line, rising | smoke that hides you from sight | Gust or Tornado clears it | conceal | 12-24 |
| Flare | teardrop flame, point up | a small harmless flame that hovers in front of you and follows, lighting dark places | water and wind put it out; double-click it | light darkness | 6-12 |
| Spark | tall zigzag going down | a lightning bolt from the sky | shelter under a platform or stone | damage | 6-14 |
| Fireworks | a line with a star at the end | a rocket bursts at the star into a shower of sparks | get out from under it; water puts sparks out; rock | wide area, light | 26 |

### Water (Right)

| Spell | Shape | Pictures | Counter | Tags | Stamina |
|---|---|---|---|---|---|
| Frostbolt | straight flick | a bolt of cold; slows | dodge, Barrier | | 8-16 |
| Icicles | one or more Vs, one per V, under a ceiling | icicles hanging from a ceiling | fire melts them | block path | 8-16 each |
| Ice Prison | circle drawn round the target | freezes foes solid | Push or Earth shatters them | | 8-18 |
| Blizzard | five-point star in one stroke, then a horizontal line | snowfall over the line | fire melts it | slow | 12-26 |
| Frost Bridge | wavy line across water | freezing a pond | fire melts it | freeze water, cross gap | 12-24 |
| Geyser | an arrow pointing up | a water jet that launches what stands on it | step off | reach height | 14-26 |

### Air (Middle)

| Spell | Shape | Pictures | Counter | Tags | Stamina |
|---|---|---|---|---|---|
| Push | circle, then a line out of it | a blast moving everything inside, heavy foes included; the only spell that lifts you | anchor, Stone Wall | push, reach height | 6-14 |
| Barrier | circle round yourself | a shell of air that sends projectiles off in random directions and keeps gas off (nothing else) | it ends after 6 seconds | | 20-40 |
| Tornado | tall narrow coil going down, like a drill bit | a funnel that swirls foes | step away | | 18-34 |
| Gust | any swoosh or flick; the stroke is the wind's direction | wind that blows light things along the stroke: shots (this replaces Wind Wall), smoke, spores, and you sideways. It cannot lift you; only Push does | heavy foes resist | cross gap | 8-18 |

### Water, newer
| Spell | Shape | Pictures | Counter | Tags | Stamina |
|---|---|---|---|---|---|
| Tide Surf | a wave: a line rising and curling over at its crest; it runs the way the crest leans | a wave carries you along the ground for 4 seconds, shoving anyone in front aside and washing out flares and burning ground; you cannot stop or turn | jump off; it ends | cross gap (ground only) | 30 |
| Octopus | a dome with both ends curling out | eight arms of water lash whoever comes close, until you move | move the caster (a push or a gust); reach past them; use up the arms | defense | 45 |

### Earth (Left + Right)

| Spell | Shape | Pictures | Counter | Tags | Stamina |
|---|---|---|---|---|---|
| Stonefall | circle, then a line down from its top | a boulder dropped on a spot | watch the warning | break stone | 14-30 |
| Stone Wall | straight stroke that starts on solid ground | a solid wall | broken by Earthquake, Stonefall and lava, not by Push | block path | 15-36 |
| Mudslide | wavy line (as Frost Bridge) | ground turned to mud; slows, stops jumping | walk out | | 20-44 |
| Earthquake | arrow with a head at both ends |
| Stalagmite | one or more peaks (^) drawn over the ground | spikes of rock that rise from the ground | step around | block path | 16-30 | the ground shakes | flyers unaffected | break stone | 45-85 |

### Earth, newer
| Spell | Shape | Pictures | Counter | Tags | Stamina |
|---|---|---|---|---|---|
| Obsidian Armor | a shield (the outline of one, drawn round yourself) | black glass for 20 seconds: shots do half, lava does nothing, you walk a quarter slower | it ends; blows that are not shots still land in full | wade lava | 40 |
| Lodestone | a sideways hairpin, out and back | a stone thrown out that finds its way back | jump or duck it, on both legs; Barrier or wind; put rock in the way | attack, twice | 18 |

### Flora (Left + Middle)

| Spell | Shape | Pictures | Counter | Tags | Stamina |
|---|---|---|---|---|---|
| Bramble | low sawtooth row of thorns | a thicket that slows to a crawl and pricks with every step | fire | block path | 14-28 |
| Spore Puff | cone, `<` (as Fire Breath, on the Flora buttons) | poison spores poured from your mouth that drift and linger | Gust clears it | | 14-26 |
| Liana | leaf and line: an almond on its point, then a line up from it | a vine that grows to a ledge or ceiling; climb it, or ride it across a gap | fire burns it | reach height, cross gap | 12-24 |
| Flytrap | open jaws, a tall narrow W | a trap: waits up to a minute, snaps on whatever steps in | jump or fly over, burn it | trap | 18-34 |
| Lily Pads | a row of flat ovals | floating leaves that carry you across water or a pit, then sink | lava burns them | cross gap | 12-24 |

### Flora, newer
| Spell | Shape | Pictures | Counter | Tags | Stamina |
|---|---|---|---|---|---|
| Berry Bush | circle | a bush where you draw it with three berries, each +10 max stamina; eaten with Tab by anyone | burn it, or eat its berries first | heal | 15 |
| Bloodhound | a dog's bone, outlined | a hound fetches the nearest page you have not read and drops it at your feet | kill it, take the page first | pages from afar | 10 max |
| Eagle | a U | an eagle snatches up whoever is inside the U and drops them toward the side it ended on | shoot or punch it down, rock stops it | cross gap (self) | 30 |
| Glowcap | a stalk and a round cap (the mushroom) | a glowing mushroom on your hat, or the top of your staff, for 60 seconds: a green light, dimmer than a flare, that water and wind do not put out | none needed: it is only a light | light darkness | 14 |

### Shadow (Right + Middle)

| Spell | Shape | Pictures | Counter | Tags | Stamina |
|---|---|---|---|---|---|
| Decoy | figure-eight | a dummy enemies notice instead of you | it takes hits and vanishes | bypass guards | 14-28 |
| Eclipse | crescent moon | darkness that shrinks enemies' sight in an area | Flare cuts through it | bypass guards | 16-30 |
| Hex | pentagram: a five-pointed star in one stroke | the marked foe takes extra damage from every spell | short time | | 14-26 |
| Black Hole | inward spiral, wide to narrow (the old Gravity Well, then Abyss) | a dark knot that pulls everything across the world toward it for 5 seconds, and swallows shots; walls and ceilings still stop what it pulls | step away | | 80 (no range yet) |
| Shadow Step | straight flick (the old Blink) | you vanish and surface along the stroke, up to 300 px | stops short of walls | cross gap | 4-12 |

### Shadow, newer
| Spell | Shape | Pictures | Counter | Tags | Stamina |
|---|---|---|---|---|---|
| Moonbeam | vertical line | a pale light falls onto the ground where the line was drawn for 30 seconds: dimmer than a flare, with a shorter reach | none needed | light darkness | 16 |
| Bat Swarm | a wide M, two spread wings | a swarm flies on until a wall, biting whoever is inside | jump over it, drop under it, a Barrier, rock | area, long reach | 32 |
| Slam | a ^ over the spot | wind rises from the ground for 0.25 s, then whoever is still on the spot is thrown up and driven down by the air | step off it; a ceiling stops the rise (not the harm) | attack, area | 30 |
| Shadow Cast | the numeral 2 | a black shadow stands there and casts what you cast, half a second behind, free, for 10 s or until you take 20 damage | hurt the caster; dodge the second shot | | 50 |

### Blood (Left + Right + Middle)

Paid for in maximum stamina, not the stamina that recovers. A cast is refused when it would take the last of the maximum, and
nothing is paid for a Faint that finds no one. There is no bleeding. Blood is more powerful than the other schools for the same reason.

| Spell | Shape | Pictures | Counter | Max cost |
|---|---|---|---|---|
| Crimson Veil | a shield | the next two times you would take damage, you take none | it is only two hits | 36 (twice the average full hit of a spell, 18) |
| Adrenaline | tall zigzag | faster on foot and stamina three times as quick for 10 seconds | it ends | 15 |
| Faint | spiral | all the target's current stamina goes and they drop (the death animation) until their stamina has recovered to 10; the maximum is kept | the target gets up by itself; it cannot walk, cast or chant meanwhile | 30 |
| Voodoo Doll | a pin: a small round head and a line down | a doll of someone you see; your punch hurts them wherever they are | find the caster; make them cast something else | steady damage, hunt | 30 max |

## Gate tags and who can answer them

- **cross gap:** Frost Bridge, Gust, Liana, Lily Pads, Shadow Step
- **reach height:** Push, Geyser, Liana
- **break stone:** Stonefall, Earthquake
- **burn growth:** Ignite, Firewall, Fire Breath 
- **freeze water:** Frost Bridge
- **light darkness:** Flare, Glowcap, Moonbeam (dimmer)
- **bypass guards:** Decoy, Eclipse, Smoke Screen (conceal)
- **block path:** Stone Wall, Icicles, Bramble

## Physical interactions

- Fire burns every Flora spell, and Bramble, Liana and Flytrap are all gates a fire spell can open.
- Fire melts Icicles, Blizzard and Frost Bridge.
- Flytrap and Stonefall hurt anyone beneath them. Spells have no teams.

## Placeholders

These work, but their pictures are stand-ins for pixel art from a free pack, which the owner's art rules ask for:

- **Pond (water and lava), Geyser column:** shapes drawn in code. The Geyser
  now carries real splash sprites (DevWizard) for their foam; the water bodies are still code.
- **Bramble, Flytrap:** bushes and ferns (the Flytrap is
  tinted red). **Lily Pads:** the swamp vine laid flat. **Barrier:** the old force bubble, now a faint pale ball with a twirl texture turning round it. **Liana:** the swamp vine hung upright.
- **Smoke Screen, Spore Puff, Eclipse:** Kenney soft smoke particles.
- **Sounds:** none of the new spells has a sound of its own; they borrow the nearest existing one (`push`, `quake`, `earth`,
  `snow`, `gravity`, `freeze`, `fire_hit`). Water has no sound at all.

## Shape risks (all tested at three sizes, tilted, stretched and shaky: `tests/checks/test_gestures.gd`)

- Water: Geyser (a closed triangle with a vent line) against Icicles (open Vs). Icicles also need a ceiling overhead, so the lab has a slab for them.
- Flora: Flytrap (W) against Bramble (sawtooth): separate by count of peaks.
- Shadow: Hex (a star that winds inward) against Black Hole (spiral): a star is ruled out of the spiral detector first.
- Air: Tornado (a tall coil) against Black Hole (a spiral): the coil goes down and is narrow, the spiral winds inward.

## Not decided

- The starter kit: one attack, one defence, one way to reposition. Suggestion: Ignite or Frostbolt, Barrier,
  Push.
- Whether Air needs more spells (it has 5 and no damage).
- How loud each spell is, if noise is used.
- Whether Growth (a cheap vine ladder) comes back, if Liana is not enough.

## Cut
- **Tsunami** (2026-10-25): cut. Its gesture lives on as `swell`, the shape of Tide Surf, Leech and Thorn Whip.

## Balance pass (2026-11-05)
The owner asked for costs and damage to follow how strong a spell sounds and how hard it is to use: a spell that must be used up close can be cheap and strong; a spell that reaches anywhere must cost a lot. The real damage numbers live in the effect scripts (and `projectile.gd` for shots); the `damage` text in `data/spells/*.tres` is stale and not shown to players.

| Spell | Cost | Damage |
|---|---|---|
| Pebble | 6 | 8 to 5 |
| Barbs | 12 to 10 | same |
| Ignite | 15 to 16 | 12 |
| Frostbolt | 15 to 14 | 6 to 7 |
| Fire Breath | 16 to 18 | 16 to 14 a tick |
| Spark | 10 (the default) to 40 | 20 to 30 |
| Stonefall | 25 to 30 | same |
| Hailstorm | 24 to 30 | same |
| Insect Plague | 34 to 28 | same |
| Flaming Sphere | 34 to 30 | same |
| Firewall | 20 to 18 | same |
| Earthquake | 75 to 60 | same |
| Black Hole | 80 to 70 | same |
| Sinkhole | 40 to 35 | same |

Families used for the reasoning: cheap and weak harassment (Pebble, Barbs, Frostbolt, Ignite, Icicles, Stalagmite, Bramble, Spore Puff, Thorn Whip, Firewall); cheap and strong but close (Fire Breath, Scythe); dear and strong from anywhere (Spark, Stonefall, Hailstorm); area and zone control; control with no damage; defence and stealth. Untested in play: the AI casts when stamina is at least the cost, so Spark will be cast less often.

## Attacking spells kept from the overnight batch (2026-11-06)

Shadow Bolt (Shadow, arrow; now Eldritch Blast, a beam) and Hemorrhage (Blood; now drawn as a drop of blood) were kept; the owner vetoed Wind Cutter, Sandblast, Sleet, Meteor, Strangler Vine and Steam Burst on 2026-11-07 and they were removed. The lessons are in `AGENTS.md` section 6 ("Inventing a spell").

Approved by the owner 2026-11-07: Supernova (Fire, a circle with a line struck through it) and Scythe (Blood, a crescent). Hemorrhage's gesture moved from the crescent to the drop-of-blood flame shape to free the crescent. Still open: Wild Shape (Druidry: the wizard becomes a bear, a different stamina pool, claw swipes only; the owner's idea, needs art and decisions), Molotov (wording unsettled).
