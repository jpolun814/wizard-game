# Wizard Game

You are one of eight wizards dropped into a world, each with an empty spellbook. Learn spells by picking up the pages scattered around the map. The last wizard standing wins.

![A walk through each of the nine places](docs/media/nine_places.gif)

## You cast by drawing

Hold down a mouse button and draw the spell's shape on the screen.

- Each spell has its own shape. Fire breath is a `<`, a geyser is an arrow pointing up, and a black hole is a spiral.

![A circle with a line down drops a boulder on two skeletons, then a cone breathes fire on two more](docs/media/draw_to_cast.gif)

- Some spells are chants: press Enter and type them.

![A wizard types a chant, then jumps, and jumps again in mid-air](docs/media/chant_skystep.gif)

The other wizards draw their spells the same way, in plain view.

![A wall of flame between two wizards in a graveyard](docs/media/graveyard_fire.gif)

Spells have no sides: they hurt whoever they touch, the wizard who cast them included.

Freeze a pond to cross it. Fire melts the ice again.

![Frost Bridge freezes a pond, a skeleton walks onto the ice, and fire breath melts it](docs/media/frost_bridge.gif)

A Barrier blows a fireball away.

![A wizard draws a Barrier and a fireball is blown away](docs/media/barrier_gust.gif)

## A match

A match has eight wizards: you, and seven others who are AI or friends over a network. You play through four worlds, chosen from these:

- graveyard
- jungle
- snowy mountains
- volcanoes
- castles
- underground caves
- portals
- ocean
- sky

## Playing

Download the latest `.exe` from [Releases](https://github.com/jpolun814/wizard-game/releases/latest) and run it. Windows may say it protected your PC: click More info, then Run anyway.

## Controls

| Key | What it does |
|---|---|
| A / D | Walk |
| W or Space | Jump |
| S | Drop through a wooden platform |
| Mouse buttons | Left casts fire, right casts water, middle casts air. Hold two or three together for the other schools |
| Tab | Open the spellbook (arrow keys turn pages) |
| Enter | Type a chant |
| Esc | Pause and see the controls |
| M | Mute |

---

## For developers

The game is written in GDScript for **Godot 4.7.2**, and the engine is all you need.

```
godot --path .                       # run the game (the main scene is the menu)
godot --headless --path . --import   # after adding or moving assets, or adding a class_name
```

### Running a server

```
godot --headless --path . -- --netserver
```

This opens a dedicated server on UDP port 24565 (set `WIZARD_PORT` to change it). Players point their server address in Settings to it (or leave it blank to play locally against AI via an automatic loopback `--netserver`). `tools/run_server.bat` also asks the router to forward the port (`--upnp`).

### Where things are

| Folder | What is in it |
|---|---|
| `scripts/` | The game, sorted by what it is: `core`, `wizard`, `brain` (the AI), `arena` (a match), `spells`, `creatures`, `terrain`, `world`, `scenery`, `screens`, `ui`, `gesture`, `fx` |
| `data/spells/` | One `Spell` resource per spell. These are the source of truth for names, costs and gestures |
| `scenes/` | The game's scenes |
| `art/`, `audio/` | Pictures and sounds, with third-party credits in `art/CREDITS.md` |
| `tools/` | Python scripts that draw the art, test runners (`tools/test.py`), and AI measurement tools |
| `docs/` | `docs/handoff/` reference chapters for each area of the code |

To read about a part of the code before changing it, start with `AGENTS.md` (the rules the project keeps and why) and then the chapter in `docs/handoff/` for that area. `02_codebase_map.md` has every script.

Some rules worth knowing before you add anything:

- Every spell is its own script, and the spell's resource names it. Don't add a branch on a spell's name to a shared script.
- Anything a player reads follows the wording rules at the top of `AGENTS.md`.
- The gesture code in `scripts/gesture/` knows nothing about spells, so it can run under `-s` where the autoloads are missing.

