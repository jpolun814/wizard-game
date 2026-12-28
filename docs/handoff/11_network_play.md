# 11. Network play (built; read this before touching anything that a second machine must see)

Friends play together over a network: one hosts, the others join by address. It is built on Godot's own high-level multiplayer
(`ENetMultiplayerPeer` on the SceneTree's `MultiplayerAPI`, `MultiplayerSynchronizer`, `@rpc`). Nothing hand-rolls packets.

## What the owner decided (2026-10-29)

- Connect over the same home network, or over the internet by typing the host's IP (the host forwards UDP port `24565`). A relay
  (Steam and the like) may come later; nothing here stops it.
- One player hosts, and the host's game is the referee for the shared things (pages, the collapse, the end of the match).
- Brains (AI wizards) fill the seats nobody takes, up to four.
- A Host / Join screen, then everyone shares the waiting room and touches the book on its stand; the match starts when the last person has.
- Friends only for now: each machine is trusted to read its own person's strokes and to say what happened to its own wizard.
- Rejoining can wait. Esc opens the menu but the world goes on.

## How it fits together

| Piece | Where | What it does |
|---|---|---|
| `Net` autoload | `scripts/core/net.gd` | host / join / leave, the roster (people in seat order, the host first), which scene each machine is in, `Net.send(node, method, args)` (an rpc to every machine in the same scene). `Net.leave()` is done at once here, and the old line lives on until what was said before has arrived (`NetLeaving`: `peer_disconnect_later`, never a bare `close()`, which throws the queue away) |
| First screen | `scenes/menu.tscn`, `scripts/screens/menu.gd` | the main scene: Play alone, Host a game, Join (address box, remembered in `user://settings.cfg`) |
| A wizard on another machine | `scripts/wizard/wizard.gd` (`share`, `is_person`, `is_likeness`, `_follow`, `_tell_others`) | a *likeness*: the same `Wizard` scene with a `MultiplayerSynchronizer` added, driven by the machine that owns it |
| Casting | `arena.casting.by` -> `_everywhere` / `arena.spawn_seen` | the driving machine pays for the spell, then every machine spawns the same spell from the same origin with the same random seed |
| Waiting room | `scripts/arena/lab.gd` (`_meet_people`, `_stepped_in`, `_go`) | likenesses of everyone, the host's address in the title, the portal waits for every person |
| A match | `scripts/arena/world.gd` (`my_seat`, `places` (in `WorldSeats`, `world.seat_work`: `spawn_seat`, `watch_roster`, `watch_falls`), `_begin_collapse`, `_back_to_room`) | seats, brains on the host, pages, books of the fallen, the collapse, the end |

**Who drives what.** Every wizard has a multiplayer authority: a person's wizard is driven by that person's machine; a brain's by the
host. Only the driving machine moves the wizard and changes its stamina, status and death. On the other machines the same node is a
likeness: `take_damage`, `push`, `pull`, `apply_debuff`, `faint`, `heal`, `drain`, `pay_max`, `stick_in_ground` and
`gain_temp_stamina` do nothing there, and `has_shield`, `is_frozen` and `lava_proof` read the synced `marks`. So a spell can safely run
on every machine: each one hurts only the wizards it drives, and the synchronizer shows the result everywhere. Playing alone, the tree
has Godot's `OfflineMultiplayerPeer`, this machine is peer 1 and the authority over everything, and every one of those checks is a
no-op.

**What is synced** (`Wizard.share`): `net_position` (a likeness glides to it, or snaps past `SNAP` px), velocity, facing, stamina,
max stamina, the cast colour and the casting pose (`net_cast_color`, `net_casting`: a likeness takes them, while a person's own hand
is ahead of the dedicated server and keeps its own) every frame; death, fainting, the animation, the stroke being
drawn (`shown_stroke`, thinned to points 8 px apart), `marks`, visibility and modulate when they change. Hurt flashes, "Interrupted!"
and chants are one-off rpcs (`_show_hurt`, `_show_interrupt`, `show_chant`).

**Names are paths.** Godot finds a node on another machine by its path, so every shared node has a name that is the same everywhere:
`Wizard<peer id>` for a person's, `Rival<seat>` for a brain's, `Page<k>` for a page laid from the seed, `Spoils<wizard>` for a fallen
wizard's book, `Raised_<wizard>_<n>` and the like for what a spell makes, `n` being the number of the cast
(`SpellCast.number`, sent with it: a machine's own count of casts leaves out those it was not told of). Anything new that must be shared needs a name like these, set before it is
added or right after.

**Scenes.** Each machine says which scene it is in (`Net.enter_scene`: `lab`, `world0`, `world1`...); synchronizers have a
visibility filter (`Net.is_here`) and `Net.send` only calls machines in the same scene, so nothing is sent to a machine that does not
have the nodes yet. It also says whether it is just coming in or answering one who has connected, so each machine knows who came after it (`Net.came_later`). A machine says it is leaving (`MatchHost.leave_network_scene`) as its screen fades, before the scene is freed. Keep that order: a scene freed in the frame it is left prints engine errors for what was already on its way (a despawn, the sync of a node that is gone), and no path in the game does that. `python tools/test.py net` runs `tests/net/net_client_check` with a dedicated server (`--netserver`) and between friends; each time the joined machine casts a wall, leaves to the menu, joins again and finds the wall (#419).
What a joiner does in the waiting room before the host is back in it is held and said once it is (`Lab._tell_host`).
Whoever comes into a scene late is shown what spells have left standing (#350, `StandingCasts`, `arena.standing`): each machine keeps the casts whose things a script declares (`standing()`, `show_standing` where the picture needs rebuilding, and `held()` where it holds someone without a `target`). Between friends the machines that have them send the cast and the state, and the newcomer runs the recipe again (`SpellCast.late`: muted, nothing paid or written down) and sets the things to that state; under the dedicated server the spawner sends the cast's `CastNode` (`CastSpawn.show_to`) and only the state is said. **A spell that leaves something behind needs `standing()` on it** (`tests/scene/c/test_standing_casts.gd` lists what each spell leaves). Pits are told apart, by whoever has them (`Terrain.tell_digs`). Burning ground (`Hazard`, group `patches`), which no cast makes as it is, is told as itself (`StandingCasts.patches`). So is the water of the pools spells have drawn from or poured into, and of their puddles (`PondTelling`); it is taken once, and only from one who was here before (`StandingCasts._poured`). The host tells the bonds made in the waiting room (`Arena._bonds_gone`). **Nobody comes late to a match's world**: `StartHold` holds it until everyone on the roster is in it (and drops one who is not in 30 s), and nobody is let in once the match has begun (`Net.set_open`), so no page is read and no book laid before a machine is there.

**The host decides:** who reads a page (`read_page` -> `_ask_to_read` -> `_page_read`), when a wizard has fallen and drops its book
(`_watch_falls`), when the collapse begins (`_begin_collapse`) and when it gives way (`_give_way`), and when the match is
over (`_back_to_room`, ten seconds after one wizard is left). Once it is decided no machine goes on to another world: the host says so
(`MatchEnd.decide`, `_stay_here`) and names the winner, and a joiner's machine declares and records its person's win only on that word, even if that person has fallen there while the word was on its way (#340). Each
machine then waits for its own person to put their stats away, so the last to read may reach the waiting room after the others. Everything that follows from the seed (the world, the pages, who holds
what, where each seat starts) every machine works out for itself.

**The world's own hazards and mobs are the same for everyone.** Landmarks that follow from the seed (pools, mud, thorns, volcano cones) every machine builds for itself. The rocks of a cave-in and the embers of an ash storm come from the seed and the world's age (`FallPlaces`): each stretch of the world has its own, and a machine makes those of the stretches a wizard is near, never by where its own player stands. Two things move, so the host runs them: a volcano (`Eruption`, named `Crater<column>`) counts down its sleep only on the host, which wakes it with an rpc carrying a seed, so every machine rumbles, erupts and throws the same lava balls together; and the graveyard's roaming skeletons (`Dead<k>`, `Mob.roams`) are walked and fought only by the host (they go after the nearest standing wizard, a person's or a brain's). On the other machines they are puppets (`Mob.puppet`): `WorldCreatures.share` sends their places, facing and wind-up every 0.05 s, `Mob._fell` makes one fall everywhere, and a blow on a person's wizard is sent to that machine (`Blows.land`, which calls `Wizard._struck_elsewhere` there with the harm, the school, the throw, how long it is stuck in the ground and who struck), since only it can feel it. A puppet decides nothing and harms no one, but counts down for itself what every machine knows of: its arrival (a raised skeleton's climb), a Faint, ice, a swing once begun, and its master's fall. `tests/checks/net_hazard_check.tscn` (removed 2026-12-18) (`seed=1` graveyard, `seed=5` ashlands) prints each copy's view to be set side by side.

**Seats.** A person's seat is their place in `Net.roster`; seats are 0 to 3 and give the look (`Net.LOOKS`: hooded, dark, pyre,
bone), the ledger and the starting place. Someone who leaves mid-match leaves a 0 in their seat (their wizard falls and drops its
book; if they left between two worlds, the book lies at their seat's starting place in the next); the waiting room closes the gaps. Playing alone, the player is seat 0 and nothing changed.

## Two copies on one computer

The network test commands went with the test suite on 2026-12-18; the copies talk over 127.0.0.1. The old `net_crowd_check` ran three copies (`role=host`, then `role=first`, then `role=second`, a second apart): a spell from one
guest to the other, through the host. Add `leave` to both copies of the match test for the one who joined to leave mid-match; add `out=DIR` and drop `--headless` for
pictures from both sides. **Never pass `--fixed-fps` to these:** a headless copy with a fixed frame rate runs faster than the clock,
so its waits end before the other copy has answered. The waiting-room test with `out=` moves the real mouse pointer.

## Known limits (tell the owner; fix when asked)

- **Works on a home network** (two computers, tested by the owner on 2026-10-29); the internet is untested. **The hosting computer
  must let UDP 24565 in.** On the owner's PC the network was marked Public and no rule existed, so joins failed until the network was
  set to Private and this was run in an administrator PowerShell:
  `New-NetFirewallRule -DisplayName "Wizard Game" -Direction Inbound -Protocol UDP -LocalPort 24565 -Action Allow -Profile Private`.
  Only the host needs it; joining goes out, which Windows allows.
- **Hazards run on every machine.** Sentinels, piranhas, thorns, gas and most spells' own objects (trees, ice) are
  simulated by each machine for itself, so in a close call they can disagree for a moment: a piece gone
  on a client and not on the host stays gone on that client only. (Not what can be worn down: see `ThingNet` below.)
- **The waiting room's dummies and turret are each machine's own;** the turret shoots at whoever is on that screen.
- **Hits are decided by the one who is hit.** A fireball that hits a likeness on your screen but missed on its owner's did nothing.
  This is the friendly choice (nobody is hit by something they dodged on their own screen); strangers would need the host to decide.
- **R (reset the room) does nothing in a network game,** and F1's summons are only on your own machine.
- **Joining once a match has begun is refused** (the joiner sees "Check the address and try again."). The door is shut in two places (`Net.set_open`): `refuse_new_connections` turns away new connections, and whoever is connected but still being authenticated is dropped (`SceneMultiplayer.get_authenticating_peers`). The engine tells a joiner nothing of either refusal and counts it as connected, so a joiner knows it was let in by the roster: a line that ends before one has come is a failed join.


## Spells that need more than spawning everywhere

Spells spawn on every machine from the one that drives the caster (`arena._spawn_everywhere`), so a Mirage, a Flaming Sphere, a Featherfall and the rest need nothing more. Four need a word more:
**Leech**: the caster's machine pays its half; every machine's `spawn_spell` drains the other half from the tethered wizard, which only the machine that drives that wizard does. **Raise Dead**: the
machine driving the master drives the skeleton and sends where it is (`Mob._raised_at`); the others show a puppet, and a blow on a puppet goes to its driver (`Mob._struck_elsewhere`).
**A blow struck by a body and not by a spell** (a creature's, a bear's claws, a golem's fists and the quake where it lands) runs only on the machine that drives the striker, so it goes through `Blows.land`, which sends it to the machine that drives whoever it hits. A punch is no spell, so the laws of spells pass it by, and it has a message of its own (`_struck_by_a_punch`, on a wizard and on every creature alike): the machine that drives the one struck lands it.
**What a spell leaves standing and can be worn down** (a Decoy, a Stone Wall, a Boulder) is made by every machine under one name (`SpellCast.named`), and one machine decides what becomes of it: its multiplayer authority, the host for a wall and a boulder, whoever drives the caster for a Decoy. Between friends, when that machine is not in the scene the host decides, and when the host is not either the lowest id of those there (`ThingNet._stands_in`). That machine tells the others through `ThingNet` (`arena.things`), and their copies only show it (`heard`; `placed` for where a Decoy has walked to). A blow only one machine knows of (a creature's, a double click on a wall) goes to the one that decides (`ThingNet.strike`). A person of the dedicated server sends no blows, so a double click is on the record of the tick (`InputRecord.tapped`, read by `WizardHand.heed_clicks`): the server does what it asks. A flare is put out by it the same way. A curse, a wound and a snail go the same way when they are washed or rested off (`ThingNet.end`): the machine that drives their victim decides. A Vacuum's bubble is ended early by the machine that drives its caster, when they are hurt; a victim who rests it off or takes a second chance has their own machine send that one a blow (`Vacuum.let_go_of`, `ThingNet.strike`). Never end a spell on a hurt shown (`_show_hurt`): it may be lost. The host looks for who eats a Glowcap, whoever drives them, and names them to all. Oil and plants that catch fire on the machine that decides tell it the same way, since a person's copy under the dedicated server is not lit by its own fire. Use it for the next such thing.
**What a blow took** is known only where the body it struck is driven, so that machine counts it (`MatchStats.hit`) and, when whoever struck is driven elsewhere, tells their machine once (`Wizard._struck_one_elsewhere`), which keeps their damage dealt, kills and Stitch. No machine counts a blow on a likeness or a puppet. Under the dedicated server the blow is struck there, and that server writes no log of its own, so it tells the people whose wizards took or struck it, for their play logs (`BlowNews`, `Wizard._log_blow`, #446; a breath run out too): no name of a wizard that person is not being shown (`Interest`), and no rival's stamina. A person's machine takes its own wizard's fall from the server's reliable word only, never from a snapshot, so the blow is written before the log closes.
**Scrying Eye**: the window is local; the eye over the watched wizard is shown on every machine (`arena.eye_on`). **Mirage**: each machine decides for itself when it fades, from where the wizards stand.
None of these has been tried over a real connection (`net_match_check` runs a match; none of the new spells is cast in it).

## The dedicated server (2026-11-06)
`godot --headless --path . -- --server` (or `tools/run_server.bat`; an exported game takes `--headless -- --server`) is the game as a host with nobody at it. `Net._ready` sees `--server`, sets `Net.dedicated` (and `Library.dedicated`, so nothing it sees is recorded) and calls `_start_dedicated`, which opens the port (`WIZARD_PORT` or 24565), caps the frame rate at 60 and goes to the waiting room. Players join with the same Join box as for any host, at the machine's address (`tools/run_client.bat` opens a window).
How it differs from a player-hosted game, and no more: it holds the first seat (the roster is [1, ...]) but has no person (a joiner is told so as they are let in, `NetJoin.welcome`; ask `Net.nobody_at`): in the waiting room it counts as having touched the book already (`Lab._touched`), and a match begins when the people who joined have touched it, never with nobody in the room; it skips the cut-scene; in the world its own wizard (`WorldSeats.give_player_to_a_brain`) is played by a brain like the empty seats; its death starts no spectating or stats; a win by it is not a win in anyone's Library; and when the last person leaves a match the server takes everyone back to the waiting room after two seconds (`WorldSeats.on_roster_changed`) so the brains do not play on to themselves. After a match it is in the waiting room again for the next people.
**Reaching it from outside the house without a forwarded port (2026-11-06):** `--server --upnp` (`tools/run_server.bat` passes it) makes `Net._open_the_router` (on a thread) ask the router for a UDP mapping of the game port with Godot's `UPNP`, print `Join at <public address>:<port>`, and remove the mapping on exit. It is opt-in so the tests never touch a router. It fails when the router has UPnP off, or when the line is shared between houses (carrier-grade NAT: an address in 10., 100.64-127, 172.16-31 or 192.168; a tunnel or a cloud machine is the answer there). Joining your own public address from the same network often fails (the router does not loop back): test from outside (a phone's hotspot) and use 127.0.0.1 on the machine itself. The Windows firewall must allow the Godot program on UDP. The Join box needs only the address when the port is the default. Tested only to the point of the server printing its public address; not yet joined from outside.

Not done: a server that is the referee (clients are still trusted: see `16_open_work.md`), the Dedicated Server export preset, a Linux build, and reaching it from outside the home network. `tests/checks/dedicated_check.tscn` (removed 2026-12-18) starts a server as a program of its own and joins it (join, touch the book, 8 wizards, the server's wizard walks, leave, a newcomer finds the server back in the room).
