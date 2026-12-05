# 29b. Server design note (Stage 0 of chapter 29; written 2026-12-05; waiting for the owner's approval)

This is the research and design that chapter 29 asks for before any building. **Nothing was built and no game code was changed.** Each section answers one of the eight items in 29's "Stage 0" list. The last sections answer the three "Things to check while building", list the standard-answer picks I made, say what I could not find a standard answer for, and say what was not verified.

## Sources (read for this note, 2026-12-05)

Godot (every page below says "Godot Engine 4.7 documentation"):
- High-level multiplayer: https://docs.godotengine.org/en/4.7/tutorials/networking/high_level_multiplayer.html
- MultiplayerSynchronizer: https://docs.godotengine.org/en/4.7/classes/class_multiplayersynchronizer.html
- MultiplayerSpawner: https://docs.godotengine.org/en/4.7/classes/class_multiplayerspawner.html
- SceneMultiplayer: https://docs.godotengine.org/en/4.7/classes/class_scenemultiplayer.html
- SceneReplicationConfig: https://docs.godotengine.org/en/4.7/classes/class_scenereplicationconfig.html
- Scene replication article (February 2023, for 4.0; it says parts may be out of date): https://godotengine.org/article/multiplayer-in-godot-4-0-scene-replication/
- Exporting for dedicated servers: https://docs.godotengine.org/en/4.7/tutorials/export/exporting_for_dedicated_servers.html
- Command line: https://docs.godotengine.org/en/4.7/tutorials/editor/command_line_tutorial.html
- Feature tags: https://docs.godotengine.org/en/4.7/tutorials/export/feature_tags.html
- Physics interpolation: https://docs.godotengine.org/en/4.7/tutorials/physics/interpolation/physics_interpolation_introduction.html and https://docs.godotengine.org/en/4.7/tutorials/physics/interpolation/using_physics_interpolation.html
- ENet: https://docs.godotengine.org/en/4.7/classes/class_enetmultiplayerpeer.html, https://docs.godotengine.org/en/4.7/classes/class_enetpacketpeer.html, https://docs.godotengine.org/en/4.7/classes/class_enetconnection.html
- CharacterBody2D (`move_and_slide`): https://docs.godotengine.org/en/4.7/classes/class_characterbody2d.html

Industry:
- Gabriel Gambetta, "Fast-Paced Multiplayer", all four parts (read): https://www.gabrielgambetta.com/client-server-game-architecture.html, https://www.gabrielgambetta.com/client-side-prediction-server-reconciliation.html, https://www.gabrielgambetta.com/entity-interpolation.html, https://www.gabrielgambetta.com/lag-compensation.html
- Valve, "Source Multiplayer Networking": https://developer.valvesoftware.com/wiki/Source_Multiplayer_Networking. **Not read.** The site answered 403 Forbidden to the fetch. A fetch of the Internet Archive's copy was refused by this session's permission check, and I did not try any other route. Nothing in this note rests on Valve's page. Where Valve's terms appear below (usercmd, snapshot, interpolation delay), they are marked as from memory and are not used to decide anything. **The owner may want to paste the page, or allow the archive copy, before approving.**
- netfox, the best-known Godot add-on for prediction (read so the choice against it is informed): https://foxssake.github.io/netfox/latest/ and https://github.com/foxssake/netfox

The game's own code was read for sections 3 and 6 and for the three checks. Line numbers are as of 2026-12-05.

---

## 1. How Godot 4.7 does a dedicated server

- **Export mode.** An export preset's Resources tab has "Export as dedicated server". It adds the `dedicated_server` feature tag and lets each resource be **Strip Visuals** (textures and materials become placeholders that keep only their size; the docs recommend it "whenever possible"), **Keep**, or **Remove** ("The file is not included in the PCK"; a scene that refers to it then fails to load). The docs do not say what happens to audio; they suggest removing audio references and loading audio with `load()`. (exporting_for_dedicated_servers)
- **`--headless`** means `--display-driver headless --audio-driver Dummy`. The `dedicated_server` tag "will also force `--headless` when running the exported project". (command_line_tutorial, exporting_for_dedicated_servers)
- **`--server` is not a Godot flag.** It is a user argument after `--`, read with `OS.get_cmdline_user_args()`, which is what the game does now (`Net._ready`, net.gd:63). (command_line_tutorial)
- **Knowing you are a server at run time:** `OS.has_feature("dedicated_server")` in an exported server build; `DisplayServer.get_name() == "headless"` for a `--headless` run of an ordinary build. (exporting_for_dedicated_servers)
- **Templates.** The docs say to use the ordinary (release) export template for a server. They say nothing per platform and **nothing about a macOS server**. The project has a "Windows Desktop" preset and a "Windows Dedicated Server" preset (`export_presets.cfg`, `dedicated_server=true`); there is no Linux or macOS preset yet.

**Plan:** three presets, "Linux Dedicated Server", "Windows Dedicated Server" (exists), "macOS Dedicated Server", each with Export as dedicated server, everything on Strip Visuals except the data files the AI and the gestures need (`data/ai/*`, `data/drag_reads.bin`, `data/gesture_clouds.bin`, `data/gestures`, `data/spells`, `data/mobs`: these must be Keep; chapter 28 C9). Audio is left on Keep at first, since `--headless` uses the Dummy driver; whether to Remove it is decided by the size measured in Stage 7. The server is found by `OS.has_feature("dedicated_server") or "--server" in user args` (the second for runs from the editor and the checks).

## 2. Authority, visibility and replication rate in Godot, and whether they fit

What Godot gives (high_level_multiplayer, class pages):
- **Authority:** the server by default, per node with `set_multiplayer_authority`. `@rpc` modes `"authority"` and `"any_peer"` ("Useful for transferring user input"); `call_local` / `call_remote`; transfer `reliable`, `unreliable`, `unreliable_ordered`; channels. The server learns who sent an rpc with `multiplayer.get_remote_sender_id()`. The docs' "Secure multiplayer design" section: "treat all client input as untrusted", "Validate RPC arguments before applying them", "Use server-authoritative logic for gameplay-critical decisions".
- **MultiplayerSynchronizer:** sends properties from the authority to other peers. `REPLICATION_MODE_ALWAYS` (unreliable, every `replication_interval`; 0 means every network frame), `REPLICATION_MODE_ON_CHANGE` (reliable, at most every `delta_interval`), plus a per-property "spawn" flag. **Visibility is per peer:** `public_visibility`, `set_visibility_for(peer, bool)`, `add_visibility_filter(callable(peer) -> bool)`, `update_visibility(peer)`, and `visibility_update_mode` IDLE, PHYSICS or NONE (manual). Object properties such as Resources cannot be synced.
- **MultiplayerSpawner:** nodes added under `spawn_path` are made on the other peers; code-built nodes use `spawn_function` with a data argument. Most important for us: "If root_path was spawned by a MultiplayerSpawner, the node will be also be spawned and despawned based on this synchronizer visibility options." (class_multiplayersynchronizer)
- **SceneMultiplayer:** `auth_callback`, `auth_timeout`, `send_auth`, `complete_auth` (while a peer is authenticating "only authentication data will be sent or received"); `server_relay`; `refuse_new_connections`; `allow_object_decoding` (off by default; it can run code); `max_sync_packet_size` 1350, `max_delta_packet_size` 65535.
- **Not in Godot:** none of these pages offers client prediction, reconciliation, interpolation of network state or lag compensation. The high-level page names client prediction only as a cost; the 4.0 article's code comment says to let the client simulate its own movement. The physics interpolation page says: "Multiplayer games often receive tick or timing based information from other players or a server and these may not coincide with local physics ticks, so a custom interpolation technique can often be a better fit."

**Does it fit "send only what is near the client's screen"?** **Yes, at the level of whole nodes.** A visibility filter per synchronizer, worked out by the server for each peer, decides who gets a node's updates; with a MultiplayerSpawner the node is also made and removed on that client as it comes into and goes out of range. That is interest management by node, which is what Valve's PVS and every engine's "relevancy" do. It does not fit inside a node: a wizard's public state and its private state (stamina, book, status times) must be in **two synchronizers** with different filters.

**What Godot does not give, and the standard answer** (Gambetta's four parts):
- *Inputs, not results:* the client sends inputs with a sequence number; the server runs them and sends state with "the sequence number of the last input it processed".
- *Prediction and reconciliation:* the client applies its inputs at once, keeps the unacknowledged ones, and on each server state sets itself to the server's state and "applies all the input still not seen by the server" again.
- *Entity interpolation:* other entities are shown "in the past", between two known server states, about one snapshot gap plus a margin behind (Gambetta's example: 100 ms).
- *Lag compensation:* the server rewinds to what the shooter saw. The owner chose "measure first", so it is left out.

**netfox (considered, not recommended).** It is MIT-licensed and offers a tick loop, rollback prediction, a tick interpolator and per-peer visibility filters. But its server "rewinds its time and resimulates the whole game" on new input, and game logic moves into its `_rollback_tick`. That is whole-game rollback: every spell, mob and hazard (82 spell scripts) would have to be rewritten to run in its loop. The owner chose something smaller: predict only your own movement and the cast pose, and let the server win. Its README also states support only for "Godot 4.x", with examples "written against Godot 4.1", and nothing about 4.7. So the plan uses Godot's own nodes for everything they cover. It adds the Gambetta pieces (an input sequence number, the replay of unacknowledged inputs, an interpolation buffer for others) as the smallest code that does what the write-up describes. **This is the one place the plan writes networking code Godot does not have; there is no engine node for it.**

## 3. Today's network code, and what each piece becomes

Today (chapter 11): each wizard is driven by the machine that owns it; spells are spawned on every machine from a shared seed; the host decides pages, the collapse, gates and the end. Below is every `@rpc`, `Net.send`, `rpc_id` and synchronizer in `scripts/` (found by grep for `@rpc|Net.send(|MultiplayerSynchronizer|MultiplayerSpawner|rpc_id(|.rpc(`; there is no MultiplayerSpawner today).

The key fact: **on the new server every wizard's authority is the server.** The existing rule "each machine hurts only the wizards it drives" (`take_damage`, `push`, `drain` and the rest do nothing on a likeness) then puts every outcome on the server, and the copies on clients do nothing.

| Today | Where | What it does | Becomes |
|---|---|---|---|
| `Wizard.share()` synchronizer | wizard.gd:1459-1473 | position, velocity, facing, stamina, max, cast colour, casting (always); dead, fainted, anim, stroke, marks, visible, modulate, look, palette, words, look_dir (on change); authority = the driving machine | Authority = server. **Split in two:** a *public* synchronizer (position, velocity, facing, anim, casting, cast colour, shown stroke, shown words, the outward marks, visible, modulate, look, dead), filtered by interest (section 5); and a *private* one (stamina, max stamina, status times, ledger changes, `last_input_tick`), visible only to the wizard's own person and to anyone watching it as a spectator. Interval 0.05 s (20 a second). |
| `_show_hurt` (unreliable_ordered) | wizard.gd:630, 1529 | the hurt flash, cry and number on other machines | Event from the server to peers whose view holds the wizard. |
| `_show_interrupt` | wizard.gd:1380, 1383 | "Interrupted!" puff | Event, peers in view. |
| `_struck_by_a_mob` (any_peer) | mob.gd:405, wizard.gd:1520 | a host's mob hits a wizard another machine drives | **Removed:** the server drives both. |
| `Casting._everywhere` → `spawn_seen` (any_peer) | casting.gd:96, arena.gd:455 | a cast spawned on every machine with the same luck | **Removed.** The client sends cursor samples and buttons; the server's `Caster` reads the stroke, `Casting` pays and spawns. Spell objects that hurt or block reach clients through one MultiplayerSpawner per world, its `spawn_function` calling the same `SpellSpawner` recipe with the same arguments, the client's copy made a **puppet** (applies nothing, as a likeness does now), plus a small synchronizer (position, rotation, alive, any state it draws) where the object moves or changes. Purely visual effects are events. |
| `read_page` → `_ask_to_read` (any_peer) → `_page_read` | arena.gd:152-212 | a client asks the host to read; the host tells everyone | The person presses **Tab** under a page (see "Things to check"); the input record carries it; the server checks `PagePickup.is_under` and `gives` and reads it. The page node is spawned state; the read despawns it. The reader's client gets an event for `PageFlight`. |
| `_pages_gone` | arena.gd:185 | tells a late machine which pages are gone | **Removed:** a page that is gone is never spawned on a client. |
| `show_eye` (any_peer) | arena.gd:488, 491 | the little eye over a scried wizard | Event, peers in view. |
| `show_chant` (any_peer) | rituals.gd:62, 78; arena.gd:497 | the ring of light of a chant | Event, peers in view. |
| `Net._said_style` (any_peer) | net.gd:270-276, 382 | each person's chosen look | Sent once in the join handshake (`send_auth`), checked by `WizardLook.is_look`, kept by the server. |
| `Net._set_roster` | net.gd:287, 387, 400, 404 | the host's list of people | The server's seat table (seat → hidden UUID or brain), kept on the server; clients get only what they show (their own seat; how many are ready in the room). |
| `Net._said_scene` (any_peer) | net.gd:298, 371 | which scene a machine has loaded | **Kept** as "this client has loaded world n": the server sends nothing about a world to a client until it says so (the same role as today's `Net.is_here` filter). |
| `_receive_play_log` / `_play_log_kept` | net.gd:338-354 | clients send their match logs to the host | **Removed:** the server writes the match log itself (section 7). A client's performance log stays on its machine (chapter 27). |
| Lab `_stepped_in(rating)` (any_peer) | lab.gd:404, 432 | a person touched the book | The touch happens in the server's simulation (the wizard reaches the lectern); "ready" is the server's own record. The rating is dropped (the difficulty is one server-wide setting). |
| Lab `_go(seed)` | lab.gd:412, 454 | the match starts for everyone | Server event to all: world number and seed. |
| Lab `_tune(seed)` (any_peer) | lab.gd:472, 477 | a chanted world name tunes the host's book | **Single-player only** (pick: on a public server one person should not choose the world for everyone). |
| World `_dead_at` (unreliable) + `WorldCreatures.share` | world.gd:261; world_creatures.gd:35-51 | the host sends the skeletons' places | Mobs are spawned state with a synchronizer each (position, facing, wind-up, dead), filtered by interest. |
| Mob `_raised_at` (unreliable), `_struck_by_the_dead` (any_peer), `_fell` | mob.gd:430-443, 586, 609, 745 | Raise Dead puppets, blows on puppets, falls | Synchronizer (as above); `_struck_by_the_dead` removed (the server drives all); a fall is the synced `dead` flag. |
| World `_pages_left`, `_lay_spoils` | world.gd:300, 306; world_pages.gd:169, 183 | pages left, a fallen wizard's book | Spawned state (pages and spoils as spawned nodes). |
| World `_begin_collapse` | world.gd:485; world_stages.gd:27 | the warning | Server event to all (the banner and shaking a person sees; 18 rule 8). |
| World `_gates_cleared` | world.gd:534; world_gates.gd:40 | gate pieces gone | Server event to all. Gates are ground a client's own movement collides with, so every client needs them (an accepted leak, like the seed). |
| World `_end_with_epilogue`, `_back_to_room` | world.gd:603, 609; match_end.gd:156, 185 | the end | Server events to all. |
| Eruption `_wake(seed)` | eruption.gd:64, 99 | the host wakes a volcano | A synchronizer on the crater (state, phase, seed) filtered by interest; lava balls are spawned state. |
| `Dice.cast(luck)` on every machine | casting.gd:94-106 | the same rolls everywhere | Server only. Clients roll nothing that changes an outcome (`Dice.looks` stays local, visual). |

The `SteadyPeer` test line (`tests/support/steady_peer.gd`) and the checks `net_check`, `net_match_check`, `net_crowd_check`, `net_hazard_check`, `dedicated_check` test the old mode; they keep running until Stage 6 removes it.

## 4. Prediction and correction (movement and the cast pose)

**One movement code on both sides.** The wizard's body already reads every movement wish through `Pad` (pad.gd), except jump (`request_jump`), drop (`drop_through`) and facing (chapter 28 W10-W12; Stage 2 fixes these). Stage 2 makes `Pad` read from an **input record** instead of `Input`. Then the same `Wizard._physics_process` moves a wizard on the server (from records received) and on the person's own client (from records just made). Physics runs at 60 ticks on both (`physics/common/physics_ticks_per_second` is the default 60).

**The input record** (chapter 28's shape, corrected by the checks below): `tick`, `walk`, `fly`, `jump` (edge), `drop`, `climb`, `let_go`, `dive`, `punch` (edge), **`read` (Tab, edge; missing from 28)**, mouse buttons, **every cursor sample since the last tick** (the `Caster` samples in `_process`, at the screen's rate, which can be faster than 60; sending only one point a tick would change the stroke the server reads), **typed keys including Backspace** (the chant box edits), `enter`, and `watch_next` (a spectator's choice). Claw, slam and smash are not separate fields: they are the mouse buttons while the body has that shape, and the server derives them.

**Sending.** One `@rpc("any_peer", "unreliable_ordered")` on its own channel, 60 a second, each packet carrying the newest record **and the few before it** (redundancy, so one lost packet loses nothing; netfox does the same). The server keeps a queue per seat and applies one record per tick. If none has come for a tick, it repeats the last one's held keys with the edges cleared. (Pick; see the standard-answer list.)

**What the client keeps:** a ring buffer of its own records and the predicted body state after each tick (position, velocity, facing, the jump buffer and coyote time, the drop timer, vine hold, swim and fly state), about one second long (60 entries).

**On each snapshot of its own wizard** (`last_input_tick = N` and the server's state at N): compare with the predicted state at N. If they match within a tolerance, drop entries up to N. If not, **snap**: set the body to the server's state, then re-run ticks N+1 to now from the kept records, in one frame, by calling the same movement step once per record. Then log the snap: tick, distance, and what differed. The owner chose "the client snaps to the server", so there is no blending. `reset_physics_interpolation()` is called after a snap, as the physics interpolation page asks after a teleport.

- Godot's `move_and_slide` page says it "uses the physics step's delta value automatically" and "should be used in `_physics_process()` (or in a method called by `_physics_process()`)". The replay is called from `_physics_process`, so the delta is right. **The page does not say whether calling it several times in one physics frame is allowed.** netfox's examples do this. Stage 3's first check proves it on our body: replay 30 recorded ticks in one frame and compare with 30 ticks run one by one.
- The replay collides with the world **as it is now** on the client (other wizards and spell objects at their shown positions), not as it was. This is the known limit of this method (Gambetta replays only the player's own inputs); the server's next state corrects any difference.
- Things the client does not predict (pushes, knock-back, freezes, roots, damage, stamina) arrive in the server's state and are taken as they are.

**The cast pose.** The client shows its own stroke trail and the staff-up pose at once (it does now: `arena._process` sets `player.casting` from `caster.is_drawing()`). Whether a spell happens waits for the server. The server's `Caster` reads the same cursor samples and either casts (an event to the caster: the spell's name floats up, as `Casting.by` shows it now) or misfires (event: the puff and "Misfire"). The client never spawns a spell itself.

**Others' wizards and puppets** are drawn about **100 ms in the past** (two snapshot gaps at 20 a second), between the two synced states around that moment (Gambetta, entity-interpolation). Each synchronizer carries the server tick it was sent at, so the client knows where each state belongs in time. Godot's physics interpolation stays on for the client's own wizard; network smoothing for the others is the small buffer described in section 2.

## 5. Interest management for this game

**The view.** A person sees a 1280 x 720 window at zoom 1.5, so 853 x 480 world pixels, ±427 px across and ±240 px up and down of the view's middle (`Eyes.HALF`, chapter 18 rule 1). The server works out each person's view middle **exactly as `Eyes.center()` does for a brain** (the wizard's position plus the camera's rest offset, kept inside the world's limits). That is one helper for both, and it answers 28's C2 (section "Things to check").

**The margin.** Something must be sent before it enters the screen, so it is already there when the client draws it 100 ms late. Margin = the fastest thing's speed × (interpolation delay 0.1 s + one snapshot gap 0.05 s + the worst half round trip the game keeps, 0.25 s, from the owner's 500 ms limit) = speed × 0.4 s. The speed is the fastest shot in `data/spells` (read by the code, not typed in). This is worked out from numbers the owner set, so it is not a new hand-set figure.

**What is sent to whom:**
- *A node in the view rect plus the margin*, unless a hidden-information rule hides it from that person: a faded (Sneak) wizard; a Hex only its caster sees; anything in the dark (unless lit, by the same `Eyes` light test a brain uses); anything behind smoke or an eclipse (`Eyes.sight_blocked`). The server uses the **same `Eyes` tests the brains use**, so a person and a brain see by one rule.
- *Always, to everyone in the match:* match state (world number, seed, the collapse warning and its shaking, gates cleared, the end, the epilogue), and the person's own wizard's private state.
- *A spectator* gets exactly what a living person at the wizard they watch would get, including that wizard's private state as the watched screen shows it.
- *Reveal chants:* the **Scrying Eye** adds the watched wizard's view to the scryer's interest; **Hunter's Mark** sends only the direction of the edge arrow, never a position; **Insight** shows a rival's stamina and pages (insight_tip.gd:53-62), so that rival's private state goes to a person only while they have Insight open and the pointer on that rival; **Rite of the Land** needs nothing (the map comes from the seed).
- *Sounds* are events sent to peers whose wizard is within the sound's hearing distance (`Sfx.MAX_DISTANCE`), not the view, since a person hears off-screen today. A sound event carries only its kind and place.

**Visibility is worked out by the server 20 times a second** (`visibility_update_mode = NONE`, then `update_visibility()` for each peer once per snapshot), so it is not checked 60 times a second for every node.

## 6. Embedded server (single-player) and dedicated server: one code path

**Pick: the listen-server pattern**, the standard Godot shape (the high-level guide's server is peer 1 and may also play). Single-player starts the same server scene inside the game, with an `OfflineMultiplayerPeer` as today. The person's wizard is fed from the **same input record**, put straight into the server's queue for that seat. Brains fill the other seats through the same queues. The rules, the tick, the recognition of strokes and the grading of chants are the server's in both cases. Only the delivery differs: no network, so no prediction or snapping is needed for the local person (the record is applied the same tick). **Pause** really pauses the tree in single-player (`SceneTree.paused`), as the owner chose. (An alternative, two scene trees in one process with `SceneTree.set_multiplayer(api, root_path)`, would run the client path in single-player too, but it doubles the memory and the work. I chose the simpler standard shape.)

**Local to a person's machine** (never on the dedicated server, built only where a person is): the camera (`GameCamera`), the HUD and stamina bar, the spellbook UI, the chant box (`RitualInput`, which only makes the typed-key part of the record), the stroke trail the `Caster` draws, the mouse cursor (`WandCursor`), sound and music (`Sfx`, `Music`), floating text and particle effects (`Fx`, `FloatText`), the F1 debug panel (plus ping and server tick time, section 7), screen shake, the Library and the person's records, settings, and the client's own performance log. The dedicated server has no camera, so the view limits must come from the world (section "Things to check", 3).

## 7. Measurement plan (chapter 27's tools)

**What runs on the server:** `MatchRecorder` and `PerfRecorder` for every match, with the match id in each file name (`match_<id>_w<n>`, `perf_<id>_w<n>`), and a server log (JSON Lines through `JsonLog`, like the others) of each connect (address, UUID, version), disconnect, rejected input, kick and client snap. Today both recorders refuse the dedicated server (`MatchRecorder.attach`: "not `Net.dedicated`"; `PerfRecorder.attach` refuses it too), so that guard changes. **Performance logging is switched on and off by a line in the server's settings file, which the server reads again when the file's modified time changes** (checked once a second with `FileAccess.get_modified_time`), so no restart is needed (pick). Headless runs have no render time (chapter 27 already writes −1 there).

**Per-match numbers:**
- *CPU:* the physics frame time per tick (`Performance.TIME_PHYSICS_PROCESS` and `PerfRecorder`'s sections: `brains`, `planner`, `scenery`, `liquids`, `terrain`, `portals`), and the process's CPU share from the operating system (`ps`/`pidstat` on Linux).
- *Memory:* `Performance.MEMORY_STATIC` and the process's resident size.
- *Bandwidth:* `ENetConnection.pop_statistic(HOST_TOTAL_SENT_DATA / RECEIVED_DATA)` once a second, summed (it "Returns and resets", so it must be sampled and added), written to the perf log.
- *Ping per person:* `ENetPacketPeer.get_statistic(PEER_ROUND_TRIP_TIME)` ("Mean packet round trip time for reliable packets"; the page does not give the unit; ENet uses milliseconds, to be confirmed by a check in Stage 3).

**The test:** on the VM, start one server process with a full match of brains and one scripted client (Stage 3's check client, run from another machine so the bandwidth is real). Record a whole match. Then add processes one at a time until the 99th-percentile physics frame passes 16.7 ms (one tick at 60) in any process, or the CPU is full. **Capacity = the processes that still keep 60.** Do it at 20 and at 30 snapshots a second, as the owner asked. Report CPU, memory and bandwidth per match, and the monthly cost of the machine measured. Prices are looked up in Stage 7, not guessed here.

## 8. Staged plan, estimates, and what must change

Estimates are for an agent working with checks, in working days, and are uncertain (no stage of this kind has been done in this project yet). **The total is about 9 to 14 weeks.** Chapter 29 gave no estimate to compare with, so I cannot say whether this is "far more than expected". The owner should judge.

| Stage | What | Estimate | Biggest part |
|---|---|---|---|
| 1 | No global match state | 3-5 days | The list is longer than 28's C8 (below) |
| 2 | Input record and pad | 4-6 days | Strokes as cursor samples in the record; chant keys; jump, drop, facing, punch, read through the pad; replay check |
| 3 | Dedicated server, one match, waiting room | 15-25 days | Spell objects as spawned puppets (82 spell scripts, one generic path plus exceptions); snapshots and the interpolation buffer; prediction and snapping; server recognition and chant grading; version check, abuse limits; three exports |
| 4 | Interest management and spectating | 5-8 days | The hidden-information rules (fade, Hexes, dark, smoke, Insight, Scrying Eye, Hunter's Mark), a check for each |
| 5 | The AI as a seat | 10-15 days | 29 unlimited and 23 unsure reads, 40 direct writes (chapter 28); `ai_trial` before and after each |
| 6 | Single-player on the embedded server; remove the old mode | 5-8 days | Every check that relies on the old mode (the five network checks, `SteadyPeer`) |
| 7 | Deploy and measure; package for others | 4-6 days | The capacity measurement; the community-server README |

**What in the current code must change** (beyond the table in section 3):
- **Statics (Stage 1).** Besides 28's C8 (`MatchState`, `Dice`, `Eyes._lights`, `ArenaGen`, `DragReads`, `MoveMap.edges`, `BrainLevel.match_level`), these hold one match's or one person's state in a static: `MatchStats` (18 statics: the person's dealt, taken, kills...; on a server this is per seat), `MatchRecorder` (`_active`, `_stamp`, `_world_number`, `_recent`, `_counts`), `PerfRecorder._active` and `PerfTimer`'s frame tables, `World.next_seed`, `WorldGraph.size` and `maze`, `Epilogue.winner_look` and `winner_palette`, `Loading.quiet`, `Lab.plain_room`, `SpellTargets._fires` (a cache keyed to one tree), `QRecognizer._last_points` and `_last_cloud` (the last stroke read: unsafe once the server reads eight people's strokes), `MoveDo._chants`, `Decoy._hints_given`, `Duel` and `Sparring` (single-player only). Data-derived constants (`static var X := Motion.of(...)`, `SpellData.SPELLS`, `Mob.KINDS`) and per-machine settings (`GameSettings`, `Library`) may stay. **The list is about twice C8's, so Stage 1 is larger than 29 implies, but it is not blocked.**
- **Wizard naming:** `Wizard<peer id>` for a person and `Rival<seat>` for a brain (wizard.gd:1430, world_seats.gd:71, 97). The node name is sent to every client (it is the node path), so **a modified client can tell people from AI and learn peer ids**, against the owner's "nothing marks which wizards are people". Every seat's wizard becomes `Seat<k>`.
- `Wizard._ready` (wizard.gd:283-286) keeps a camera only on `is_person()`; on a server nobody is a person.
- `Punch.tick` reads `KEY_P` directly (punch.gd:31); `Spellbook._input` reads Tab and calls `read_page` (spellbook.gd:192-212); `Caster` reads the school buttons from `Input` (caster.gd:112-116); `Pad` reads `Input` (pad.gd). All move behind the input record.
- `arena._process` sets `player.shown_words`, `casting`, `cast_color`, `shown_stroke` from local UI (arena.gd:383-395): on the server these come from the seat's record.
- `Net` (all of it), `Lab`'s start, `WorldSeats` (seats from the server table; `my_seat`, `places`, `give_player_to_a_brain` lose their branches on `Net.online()`), `Casting._everywhere`/`seen`, the mob puppet paths, `Eruption`'s wake, `WorldCreatures.share`.
- `MatchRecorder.attach` / `PerfRecorder.attach` guards (section 7).
- `Library.dedicated` and `BrainLevel` (server-wide difficulty from the settings file).
- Insight shows every wizard's stamina and pages (insight_tip.gd:56-61), and `stamina` is synced to everyone today: that becomes private state (section 5).

---

## Things to check while building (the three the owner was unsure of)

**1. Where does the game show a wizard's name today?** **Nowhere.** I searched `scripts/` for every label, `draw_string` and text that could carry a wizard's name (`.name`, `Rival`, name lists, the end screen, the stats screen, the Library, the epilogue, the cut-scene). The only title a player ever reads for a wizard is the Insight tooltip, which calls **every** wizard "Hooded Wizard" ("every wizard is called this, whatever it wears", insight_tip.gd:7, 54). A person's wizard has no name, and **there is no list of wizard names the AI uses**. So the "Names" row has nothing to do on screen. The only name is the hidden node name, which does mark people from AI (`Wizard<peer>` vs `Rival<seat>`, above); renaming every seat `Seat<k>` fixes it.

**2. How does a person's P key punch, and how does a person read a page?**
- *Punch:* `Wizard._physics_process` calls `punch.tick(delta)` every tick (wizard.gd:917). `Punch.tick` reads `Input.is_physical_key_pressed(KEY_P) and wizard.is_person()` and swings on the press edge (punch.gd:25-34). It reads the physical key directly, not an input action and not the pad. A brain calls `punch.swing()` (brain_hands.gd:255). For Stage 2: `punch` becomes an edge in the record, read by `Punch.tick` from the pad.
- *Page:* **it is not a walk-over.** A page is read by pressing **Tab** (the `book` action, `physical_keycode 4194306` = Tab in project.godot) while standing under it: `Spellbook._input` finds `PagePickup.underfoot(tree)` and calls `arena.read_page(lying, player)`; with nothing underfoot, Tab opens the book (spellbook.gd:192-212; page_pickup.gd's header: "Tab reads it into the spellbook"). The page shows "Press Tab to read" (page_pickup.gd:136). A brain calls `read_page` directly (brain_travel.gd:576). **This differs from chapter 29's wording ("walk-over"), so I note it here.** For Stage 2: a `read` edge in the record; the server reads the page under that seat's wizard. Opening the book with no page underfoot stays local to the person's machine.

**3. Does a dedicated server keep a `game_camera` node?** **Today, yes, by accident.** Read from the code, not run (the owner asked for no building; a probe would be a new scene). The wizard scene has a `Camera2D` with `game_camera.gd` (scenes/wizard.tscn:24), which joins the `game_camera` group in `_ready`. `Wizard._ready` frees it unless `is_person()` (wizard.gd:283-286). On today's dedicated server, the server's own seat-0 wizard is made as `world.player`; it is a person at `_ready` (no brain yet, and the server is its authority). Its camera is kept, and the arena sets its limits (arena.gd:69-78). Only afterwards does `WorldSeats.give_player_to_a_brain` set `human = false` and give it a brain (world_seats.gd:87-91). So `Eyes` on today's server clamps every brain to **that one wizard's camera limits**, which are the world's limits, and the answer happens to be right. **On the new server no wizard is "the player", so there will be no camera.** Then `Eyes.center()` would not clamp (eyes.gd:89-91), and a brain's screen near the world's edge would differ from a person's. Fix, as 28 says: `Eyes` and the server's interest management take the view limits from the World (the same numbers `arena.gd:70-78` gives the camera), never from a camera node. A one-line probe in Stage 1 confirms it.

---

## Standard-answer picks (where chapter 29 did not decide)

1. Godot's own SceneMultiplayer, MultiplayerSpawner and MultiplayerSynchronizer for state and visibility; **not** netfox (section 2).
2. Spell objects reach clients as **spawned puppets** through one MultiplayerSpawner per world (`spawn_function` calling the same `SpellSpawner` recipe), with a synchronizer only where the object moves or changes. Visual effects and sounds are events.
3. Two synchronizers per wizard: public (interest-filtered) and private (owner and spectators).
4. Input: an `any_peer`, `unreliable_ordered` rpc on its own channel, 60 a second, each packet with the last few records. A missing tick repeats the held keys with edges cleared.
5. Snap tolerance: the predicted position may differ from the server's by **less than 1 world pixel** (one art pixel; rule 5) before a snap. Below that the two pictures cannot be told apart.
6. Interpolation delay for others: two snapshot gaps (100 ms at 20 a second), as in Gambetta's example.
7. Interest margin: the fastest shot's speed × 0.4 s (section 5). Visibility recomputed once per snapshot.
8. Version check: `SceneMultiplayer.auth_callback`. The client sends the game's version (and its look) as auth data. On a mismatch the server sends one auth message with the refusal and disconnects; the client shows **"update your game"** (owner, 2026-12-05).
9. `server_relay = false` (clients need not know of each other's peers; the server sends everything). `allow_object_decoding` stays off.
10. Abuse limits: input packets per second and bytes per packet counted per peer; a malformed record is dropped and counted; past the limit, `disconnect_peer`. Joins per address counted by `ENetPacketPeer.get_remote_address()`. The numbers are set in the admin settings file and written in the community README.
11. High ping: the warning shows when ENet's mean round trip stays above 500 ms. The wizard falls when ENet's own timeout passes (`set_timeout`, today 8 s, `GIVE_UP_MS`). That reuses an existing figure.
12. Embedded server: listen-server in one tree (section 6).
13. Seat ids: the server gives each connection a UUID made from `Crypto.generate_random_bytes` (not `Dice`, which is for the world's chance and seeded; a session id must not be guessable). Rule 8 is about "everything left to chance" in play; an id is not play. **Confirmed by the owner, 2026-12-05.**
14. Deploy: a **systemd service** (`Restart=on-failure`, logs to journald and the log files), not Docker. It is one program with no dependencies to bundle, so a container adds an image to build and nothing more. Reference: https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html (linked, not read in this stage; Stage 7 reads it).
15. Gate changes and Sinkhole digs go to every client (the client's own movement collides with that ground), an accepted leak like the seed.
16. Chanting a world's name in the waiting room (`_tune`) is single-player only.
17. Server performance logging is switched by the settings file, which is read again when it changes.

## What I could not find a standard answer for

- **Valve's article:** not read (403; the archive copy was refused by the permission check). Gambetta's series covers the same ground and was read in full. Nothing here depends on Valve.
- **Whether `move_and_slide` may be called several times in one physics frame.** Godot's page does not say. netfox's examples do it. Proved or disproved by Stage 3's first check.
- **A macOS dedicated server.** Godot's docs say nothing about macOS headless or server builds (signing, running an `.app` from a terminal). I also **have no Mac here**: the owner's "tested on all three from day one" **cannot be done on this machine**. Testing it needs a Mac the owner has, or a rented cloud Mac (AWS rents Mac machines by the day, at a cost far above the hosting budget; price not looked up). **Owner, 2026-12-05: the Mac is tested later.** Stages 3 to 7 build and test the Linux and Windows servers; the macOS preset is made but not run until the owner arranges a Mac.
- **Linux testing from this Windows PC:** possible under WSL or Docker if either is installed here (not checked). Otherwise the first Linux run is on the AWS VM.
- **The unit of `PEER_ROUND_TRIP_TIME`:** not stated in the 4.7 page.
- **Network interpolation in Godot:** none built in; the physics interpolation page itself says a custom technique often fits better. The small buffer in section 4 is the standard answer from Gambetta.
- **Whether stripping audio from the server pack is safe:** the docs suggest it only with `load()` at run time. Left on Keep.
- **Whether many synchronizers with per-peer filters cost too much on the server:** no figures in the docs. Stage 7 measures it.

## Not verified

- Nothing was run except the baseline (`python tools/test.py`, `python tools/run_checks.py`; results in the report to the owner, not here).
- The game_camera answer is from reading code; it was not probed.
- Line numbers are as of 2026-12-05. Another session may be editing `scripts/brain/` and `wizard.gd`; re-grep before acting on any.
- The estimates are judgment, not measurement.
