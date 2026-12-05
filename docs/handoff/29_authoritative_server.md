# 29. Authoritative server (planned, not built; written 2026-12-05)

The owner wants the game to run on an always-on server in the cloud, where AI wizards and people are seated the same way, as in other multiplayer games. This chapter is the plan and the owner's decisions. A cheaper model builds it, in stages. **Read it whole before touching anything.**

Read first: `CLAUDE.md`, `11_network_play.md` (how it works today), `28_server_bot_audit.md` (what the AI needs before it can be a server seat), `27_performance_tracking.md` (the logging that must go on working), and `18_human_limits.md`. The research stage (Stage 0) comes before any building.

## What the owner decided (2026-12-05)

| Question | Decision |
|---|---|
| Design | **Authoritative server.** The server runs the one real simulation (movement, spells, damage, pickups, deaths). Clients send inputs and draw what the server tells them. |
| Friend hosting ("host, others join by IP") | **Removed** at the end. One code path. |
| Playing alone | **Embedded server:** the game starts the same server code inside itself. Single-player and online use one path and the same rules. |
| Match size | Up to 8 wizards. Any seat nobody takes is an AI (a brain). |
| Where it runs | A rented **AWS Linux VM**. The same server must also run on **Windows and Mac** (all three exports equally from day one, tested on all three). |
| Hosting budget | A few dollars to tens of dollars a month. Capacity at launch is whatever the first measurement shows; "dozens of matches" is a later goal that needs more machines. |
| Matches per process | Build **no mutable global state**: every match's state lives in a per-match object (the owner: "we shouldn't bother with static state at all"). Run **one match per process** to begin with, many processes; one process holding several matches is allowed later only if it is measured to pay. |
| Matchmaking | **One waiting room, auto-start.** The waiting room (the "lab" with the book on its stand) is kept, run by the server. A match starts when everyone in the room is ready, or a timer ends; AI fills empty seats. |
| Identity | **Anonymous name per session.** A Steam login comes later; design so it can be added (a player id the server can attach a login to). |
| Saved data (library, rank, records) | **Stay on the player's machine** for now. |
| Transport | Godot's own **ENet over UDP** (`ENetMultiplayerPeer`, `SceneMultiplayer`), as now. Steam later. |
| Tick rates | Simulate at **60**, send updates at **20 a second**; clients smooth between them. Measure 30 as well and report. |
| Prediction | The client predicts **its own movement and the cast animation**. Whether a spell happens, and its damage, wait for the server. The server corrects the client; the client snaps to the server. |
| Gestures | The **server recognizes the shape.** The client sends the mouse positions and buttons. |
| Chants | The client sends **each typed letter** to the server; the server grades it. |
| Visibility | The server sends a client only what is **near its screen** (interest management), so a modified client cannot see in the dark, through smoke, or hidden things (Sneak, Hexes only their caster can see). |
| World data | **Seed for everything, as today** (the owner's choice). **Accepted risk:** a modified client that knows the seed can work out every page, portal and gate position. It can be tightened later (see "Later"). |
| Effects | **Important things as state, visuals as events.** Things that hurt (shots, fires, rocks, creatures) are server state sent to clients in range. Purely visual effects are events the client draws. |
| Mismatch | **Server wins; the client snaps to it.** Log each snap so it can be fixed. |
| Anti-cheat on day one | The server decides all outcomes. No separate anti-cheat software. |
| Abuse limits on day one | A cap on message rate and size per client; ignore malformed input; kick a client that breaks the limits; limit joins per address. |
| Versions | The server and client compare a version number on connect. A mismatch refuses the join with a clear message ("update the game"). |
| A person disconnects | **Their wizard falls** (as today: it falls and drops its book). No rejoin to the same wizard. |
| After a wizard dies | The player **watches the match, with a leave button.** The server sends the spectator what a living view of that wizard would get. |
| Logging | **Whatever is recorded now must keep being recorded on the server** (the match log and the performance log, per match, with the match id in each file name; plus a server log of connects, disconnects, rejected inputs and client snaps). **Performance logging must be switchable on and off on the server** (a setting, no restart). |
| Deploy | The builder chooses the simpler standard way (systemd service, or Docker) and says which, and why. |
| AI on the server | **Only what a player could know.** The "unlimited reads" in `28_server_bot_audit.md` are fixed as part of this project. The AI has a **per-tick time budget** per match so one match cannot lag the others. |
| Builder's unknowns | **Pick the standard answer for Godot servers and record it** in the report. Do not stop for each. |
| AI turning | **Facing follows the walk, like a person's.** To face a rival the AI takes a step that way. There is no "face" input. |
| AI and creature stats | **The AI learns creature damage, speed and shots by seeing them strike**, not from data it has not met. |
| AI chants | **The AI types each chant letter by letter and is graded like a person**; a chant can come out worse or fail. |
| Waiting room start | **Only when everyone in the room is ready.** No timer, no kick for idling: someone who waits, waits (they can leave and join another room). |
| High ping | Show it in the debug panel. If ping stays above about **500 ms**, warn, then treat it as a disconnect (the wizard falls). |
| Names | **No typed names.** Each connection gets a hidden UUID from the server. If the game shows a wizard's name anywhere, a person gets a random wizard name from the same list the AI uses. The builder finds where names are shown today and says so. |
| Human or AI | **They look the same.** Nothing marks which wizards are people. |
| Moderation | **Nothing yet** (wait for the Steam login). The server log must still record each connection's address and UUID so it can be added. |
| AI difficulty | **One server-wide level, set by the admin** in a server setting. The difficulty crystals stay single-player. |
| Sparring room | **Single-player only** (on the embedded server). |
| Match end | **Everyone returns to the waiting room** after the end screen (ten seconds, as today); the room starts the next match when all are ready. |
| Pause | Single-player **really pauses** the simulation. Online, Esc opens the menu and the world goes on, as today. |
| Server address | A **default address in a settings file** the game reads (the Play Online button connects to it). The owner can change it there; an address box may be added for people who run their own server. |
| Other people's servers | **Supported:** document and package the server build so anyone can run one (a README for it, the settings file, the admin settings). Not a first-launch goal; do it in Stage 7. |
| Seed | Sent **when the match starts**, as today. |
| Telemetry | Ping and server tick time show **only in the debug panel (F1)**. |
| Lag compensation | **Measure first.** Build without it; add it only if play tests show it is needed. The server's world is the truth. |
| Worlds | **The server decides** when to move to the next world and tells every client (world number and seed); clients follow with a short loading moment. |
| Chat | **None.** No emotes either. |
| Server crash | Players see a clear **"connection lost"** message and go back to the menu. The service restarts. Log the crash with the match log. No resuming. |
| Build order | **In stages, each one playable and proved by a check.** The old network mode keeps working until the last stage. |

## Standing orders that bind this job

- Standing order 2 (standard practice): use Godot's high-level multiplayer first (`SceneMultiplayer`, `MultiplayerSynchronizer`, `MultiplayerSpawner`, `@rpc`), then the industry's; give the owner links. Do not hand-roll packets.
- Standing order 1 binds the AI work (Stage 5): no new hand-set weight, wait, threshold or veto. `23_movement_planning.md` 27a: a collapse is read only once the wizard sees or feels it, "NOT the clock".
- Rule 8: everything left to chance comes from `Dice` and the match seed. The server, the clients and the embedded server all use the same seeded rolls.
- "No static world-state flags" is now a plan, not just a rule (Stage 1).
- Never commit, push or delete the owner's files without being asked. Use `uv` for Python.

## Stage 0: research and a design note (do not build yet)

Write `docs/handoff/29b_server_design_note.md` and **stop for the owner's approval**. It gives, with links:

1. How Godot 4.7 does a dedicated server (headless export, `--headless`, `--server` flags, the Linux, Windows and Mac export templates, the `dedicated_server` export mode and what it strips). Links to the Godot docs.
2. How `SceneMultiplayer` and `MultiplayerSynchronizer` do authority, visibility filters (interest management), and replication intervals; whether they fit "server sends only what is near the client's screen". If not, say what Godot's docs and the standard practice (snapshot interpolation, client prediction and reconciliation) recommend instead. Read the standard write-ups the owner will recognise: Valve's "Source Multiplayer Networking" and Gabriel Gambetta's "Fast-Paced Multiplayer".
3. How today's network code (see `11_network_play.md`: each person's machine drives its own wizard, spells run on every machine from a shared seed) maps onto a server that owns everything. List each `Net.send`, `@rpc` and synchronizer, and what each becomes.
4. The prediction and correction design for movement and the cast animation (what the client keeps, what it re-simulates on a correction). The game is a 2D platformer with `CharacterBody2D` wizards at 60 physics ticks: say how the same movement code runs on server and client.
5. Interest management for this game: what "near the screen" means (the size of the view, a margin), and what must always be sent (the match state, the collapse, whom the player may spectate).
6. How the embedded server (single-player) and the dedicated server share one code path, and what is local to a person's machine (the camera, the HUD, sound, the mouse).
7. Measurement plan: how many matches a small VM runs (CPU, memory, bandwidth per match), using the performance tools of chapter 27.
8. A staged plan with an estimate for each stage, and the list of what in the current code must change. Say what you could not find a standard answer for.

## Stages

Each stage ends with: its checks pass, `python tools/test.py` and `python tools/run_checks.py` show no new failures compared with the baseline you record before you start, and a report. **Nothing is committed unless the owner asks.**

### Stage 1: no global match state

Move every static that holds one match's state into a per-match object that the match owns and passes down (the list is in `28_server_bot_audit.md` C8: `MatchState` stage, `forced_biome`, `pending`, `ledgers`, `vitals`, `snails`; `Dice` seed and the cast and fresh counters; `Eyes._lights` and `_lights_frame`; `ArenaGen` world size and walls; `DragReads` caches). Read-only data caches (`BrainStrokes`, `BrainMoves`, data files) may stay. Proof: two matches with different seeds run one after the other in one process, and then side by side, with identical results to running them alone (a check). The existing checks still pass.

### Stage 2: the input record and the pad

Every action a person takes enters through one per-tick **input record**, and the brain emits the same record. The shape (from the audit): the tick, walk, fly, jump (a pressed edge), drop, climb, let go, dive, punch (an edge), mouse buttons and cursor position, typed letters, Enter, and the claw, slam and smash of the wild shapes. Put jump and drop through the pad (`request_jump` and `drop_through` become pad flags); make facing follow the walk (the owner decides below how a brain turns); a stroke is a run of cursor positions, a chant is a run of typed letters plus Enter. The existing brain keeps working: it writes the same record. Proof: a recorded run of a person's inputs replays to the same result, and the old checks still pass.

### Stage 3: the dedicated server, one match, the waiting room

A headless export that runs the waiting room and a match for the people connected, with brains in empty seats; clients send input records and get snapshots at 20 a second; client prediction and correction for movement and the cast animation; the server recognizes strokes and grades chants. Version check, abuse limits, name per session. Linux, Windows and Mac exports. Proof: a scripted client connects to a local server, plays a full match with simulated latency (50 to 150 ms) and packet loss (up to 5%), and its view agrees with the server's within a stated tolerance; the same check on all three platforms; a modified client sending impossible inputs is rejected.

### Stage 4: interest management and spectating

The server sends each client only what is near its view (plus a margin) and what hidden-information rules allow (Sneak, Hexes only the caster sees, dark, smoke). A dead player's client receives a living wizard's view. Proof: a client with a hidden or faded rival nearby is not sent that rival; a check per hidden-information rule.

### Stage 5: the AI as a seat

The brain is a seat on the server, same as a person, emitting input records on the server's tick, fed by the per-match frame snapshot (all brains read the same world, whatever the order they run in). Fix the audit's "unlimited reads" (stage by stage, starting with `known()` returning remembered records), the collapse clock, and the direct writes. Per-tick AI time budget per match. Proof: `python tools/ai_trial.py` before and after shows the AI got no worse; a check per fixed read (the brain does not know a thing it has not seen).

### Stage 6: single-player on the embedded server, and removing the old mode

Single-player starts the same server code inside the game. Then remove the friend-hosting code (`Host`, `Join`, the IP box, the old `Net` paths, the `likeness` machinery that is no longer needed), its docs and its checks, and update `11_network_play.md`. Proof: the whole test suite passes with the old mode gone.

### Stage 7: deploy and measure

Put the Linux build on the AWS VM, run it as a service that restarts on a crash, give it logs, make performance logging switchable, and measure how many matches fit (CPU, memory, bandwidth). Write the deploy steps as a short chapter. Report the capacity and the monthly cost. Then package the server build so anyone can run one (a short README, the settings file for the address, port, AI difficulty and logging, and the admin settings).

## Open questions

None are left for the owner. The three the audit raised (turning, creature stats, typed chants) are answered in the table above. Anything not decided anywhere in this chapter: pick the standard answer for Godot servers and record it in the report. **Stop and tell the owner** only when a step does not match the code, a stage needs more than twice its estimate, or a decision above turns out to be impossible or costs far more than expected (say what and what it costs).

## Things to check while building (the owner was unsure)

- Where does the game show a wizard's name today (the table's "Names" row)? Say where, and whether a person's wizard has one.
- How does a person's P key trigger a punch, and how does a person's walk-over read a page (the audit could not find either path)? Both are needed for the input record in Stage 2.
- Does a dedicated server keep a `game_camera` node (the audit's C2)? The view limits must come from the world, not the camera.

## What the anti-cheat does and does not cover

The server's authority and the abuse limits protect **the owner's own server** from modified clients. Anyone who runs their own server from the packaged build (a decision above) can also change the server's code, so nothing the server decides can be trusted there, and the game makes no promise about it. Say so in the community-server README. The "seed for everything" choice is an accepted risk even on the owner's server: a modified client can work out where pages, portals and gates are.

## Later (not in this plan)

- Steam login and the library, rank and records on the server.
- Tighten the "seed for everything" choice: send terrain in chunks near the player, and pages, portals and gates only in range, so no client holds the whole map.
- Several matches in one process, if it is measured to pay.
- Rejoining a match, matchmaking by rank, regions.

## Reporting

Say how long a stage will take before starting. Report every 15 minutes. At the end of each stage, give: what changed (file by file), what you proved and how, what you did not check, the list of standard-answer picks you made, and a hand-play checklist the owner can walk through on two real machines. You cannot hear sound or feel the controls: say so.
