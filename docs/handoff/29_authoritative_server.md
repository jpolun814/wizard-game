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

**Stage 2 as built (2026-12-05).** `InputRecord` (`scripts/wizard/input_record.gd`) is the one per-tick record. `PersonInput` (`person_input.gd`) makes it from a person's keys, from every cursor sample of every frame drawn (`Wizard._process` calls `keys.sample()`), and from what the person types into the screen's chant box; a brain fills the same record (`wizard.pad`, `Pen`, `BrainChant`). The body reads only `wizard.pad` (`Pad` holds the record): `Wizard._physics_process` takes the record (`_take_input`; a record played back from `tape_in` takes the place of keys and thinking, `tape_on` writes every tick's record to `tape_out`), then the chant box and the caster read it. Held values (walk as a share of the wizard's walking pace, fly, climb, let go, dive, decoy) stay until changed; edges (jump, drop, punch, read, enter, escape, watch_next), the buttons, the cursor samples and the typed keys are spent at the end of the tick. Strokes: `Caster.read(record)` begins a stroke at the first cursor sample with a button down, grows it with every sample, and reads it in the tick the buttons are let go; the brain's `Pen` only walks the cursor along the stroke (a person's own stroke goes through the same call). `StrokeReader` keeps the stroke made ready for the recognizer (it was two statics in `QRecognizer`), one per caster. Chants: `ChantBox` (`chant_box.gd`, `wizard.chant_box`) is opened by Enter, filled by typed keys, closed by Esc and said by Enter for every wizard; `RitualInput` is only the person's screen for it; `Rituals.said(speaker, ...)` replaced `finished`/`said_by`. A blow of `Wizard.INTERRUPT_DAMAGE` or more now breaks a stroke being drawn for anyone (it was the brain's own rule). Proof: `input_replay_check` (a match played from its records alone is the same match), `two_casters_check`.
**Left that is not a key** (step 8): the brain writes no wizard field; it asks through `pad`, `pen` and the chant box only. What still reaches the body without a key behind it: `Pen.drop()` from a dormant brain (`wizard_brain.gd`, a sleeping AI lets go of a stroke) and a sky brain (`sky_brain.gd`); `wizard.walk()` converts a speed in pixels to the record's share of the walking pace. A brain does not mistype: its chant is typed perfectly, so a chant comes out worse only when it is stopped or the box will not open (owner rule 18: no made-up mistakes). Outside the brain, still read from the machine, not the record: a double click that snuffs a flare or crumbles a stone wall (`Arena._input`), the pause, mute, night and restart keys, the book's page turning, the wand cursor, the match recorder's raw-key log (`MatchRecorder`), the waiting room's words (`RitualInput.hears`).

### Stage 2b: make the checks fast (owner, 2026-12-05)

The owner cannot wait half an hour for the checks at the end of every stage. **Targets: the full set in no more than 10 minutes, and 5 if it can be done; the set a change needs while building in about 2 minutes.** This stage changes no game code and no check's bar.

What the owner decided: **this PC only** (6 cores, an AMD Ryzen 5 3600; no rented cloud machine); **two tiers** (the checks a change can affect while building, the full set at the end of a stage); a slow check may be made shorter **only with proof, one at a time** (put the bug it catches back, show it still fails; if it cannot be shown, leave the check alone). Standing order 4 still holds: never loosen a bar, never add a wait, a check is run once and a failure is a failure.

What is known (from the last full run's `times.json` in the temp folder `wizard_checks`): 174 check runs, about **75 minutes of CPU work in all**, 13 that take over a minute and 48 over 20 seconds. On 6 cores that is at least about 12 minutes however well it is shared out, so **the work must shrink, not only run better**. The timings were taken while other sessions ran, and some entries may be stale (a check that was later split). Measure again on a quiet machine first.

Steps, in order, each measured (time of the full set before and after) and each re-run on the checks it touches:
1. **Measure.** Run the full set alone on a quiet machine. For each check: its seconds, how much of that is Godot starting up and the project loading (run a check that does nothing), and how many ticks it simulates. List the checks by time, and how long the longest chain is (the set cannot finish faster than that, however many cores). Say where the 75 minutes goes.
2. **Research the standard ways** (test impact analysis, build and test result caches, test sharding; give links) and say which fit a Godot project whose checks are deterministic and run in a copy of the project (`tools/steady.py`). Do not build a tool Godot or a standard one already offers.
3. **Startup cost.** If a large share is Godot starting up 174 times, run many small checks in one process, one after another, with each check's world freed after it. Prove a check's result is the same alone and in a batch (the checks are deterministic, so it must be).
4. **Run only what a change can affect** (tier 1). Read `tools/test.py --changed` first and extend it, not replace it. Say how it finds the checks a change affects (for example the files a check loads, found by tracing what it loads when it runs). It must never skip a check that a change could affect: say what it cannot know, and fall back to running the check.
5. **Remember results that cannot have changed** only if step 4's tracing can prove the check's inputs are the same (a pass is kept against a fingerprint of every file the check loaded plus the seed); otherwise do not. A check that was skipped is reported as skipped, never as passed.
6. **Share the work better.** Start the longest first (the runner already does); split any check longer than about a minute into shards that run side by side, the way `soak_check` and `brain_spells_check` already are; give the runner no more parallel copies than the machine can run at full speed (more than 6 on 6 cores slows everything).
7. **Only then**, and only with proof, shorten what a slow check simulates (see above).
8. **Two documented commands:** the fast set while building, and the full set at the end of a stage, with the time each takes, written into `07_testing.md` and in `CLAUDE.md`'s "Run, test and look" section. Say plainly what the full set now takes, and what it cannot go below on this PC. If the target of 10 minutes is not reachable without losing coverage, **stop and tell the owner what is** and what each further step would cost in coverage.

Proof: the same checks, with the same results, in less time. Run the full set before and after on a quiet machine and show the two lists of results are identical (a check that failed before fails after, and a check that passed passes), with the times. Put a bug back into three different checks (one fast, one slow, one in a batch) and show each still fails.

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

## Stage 3 as built (in progress; written 2026-12-07)

Build order and proofs follow the owner's instruction "build": code first, compile-only, tests after the Stage 3 code is finished (memory `build-all-before-testing`). Checks put off until then are listed under "Deferred checks".

### Slice 1: one movement step in game code (built, not yet tested)
- **Built:** `scripts/wizard/wizard_step.gd` (`WizardStep`): `tick(w, record, delta)` is the whole movement (timers, fall, vine, drop, steer, shoved, move_on, turn, end of tick). `Wizard._physics_process` calls it with `pad.record` after its input, hand, chant box and brain. The old `_end_tick` helper was removed (no other caller). `WizardStep.refresh_contact(w)` runs one slide with zero velocity and puts the velocity back, to refresh contact after a restore.
- **Silent replay:** `Wizard.replaying` (default false). Five sound or particle calls in `wizard_motion.gd` (two jump sounds, the feather burst, two landing and step cues) are skipped while it is true. Stamina, spending and timers still run.
- **Probe, changed:** `tests/scene/movement_replay_test.gd` now calls `WizardStep.tick` (its own copy is gone), and its restore run calls `WizardStep.refresh_contact` after the restore.
- **Compile:** `godot --headless --import` and `--quit-after 200` show no parse errors.
- **Before this slice (probe results, from the last run before the refactor):**
  - Real `_physics_process` equals the copy, and two or four ticks per frame equal one tick per frame, exactly, for: a flat walk, a jump with landing, a slope walk.
  - Restore on the ground: exact. Restore airborne from an airborne body: exact. Restore airborne from a landed body: six fields differ (position 1.09 px, velocity 16.3, coyote 0.43, stamina 0.002, `placed_at`, `was_last`). The cause is contact state, which a restore cannot set.
- **Expected effect of the refresh:** the landed case should go green if the zero-velocity slide sets contact correctly and does not push the body. Unverified.

### Predicted-state list (what the client keeps per tick and a snap must restore)
From the probe's snapshot (all settable by name in `restore`): `global_position`, `velocity`, `air_vx`, `shove`, `slide`, `coyote`, `jump_buffer`, `jump_strength`, `air_jump_ready`, `air_jump_time`, `stamina`, `placed_at`, `stepping`, `launched`, `drop_time`, `step`, `swim_time`, `sink_time`, `tangle_time`, `surf_time`, `surf_dir`, `grace`, `source_grace`, `facing`, `flying`, `fly_box`, `fainted`, `faint_left`, `dead`, `drawn`, `max_stamina`, `infinite_time`, `firm`, `firm_for`, `wedged`, `was_last`, `since_spend`, `veil_cool`, `feather_time`, `feather_motes`, `rock_about`, `rock_look`, `rage_time`, `shield_time`, `rocket_time`, `fear_time`, `wind`.
Not in the snapshot, each needs a decision: `bear` (wild shape), `golem`, `lungs`, `mending`, `barrier`, the vine hold (`vine`), `pen`, the chant box, the hand (strokes). Contact (`is_on_floor`, `is_on_wall`, floor normal) is not settable: it comes from the last move (handled by `refresh_contact`, unverified).

### Picks made (where chapter 29 left it to the builder)
- The movement step is one static function (`WizardStep.tick`), not a node. Replay and prediction call it again.
- Replay silences sound and particles with a flag on the body (`Wizard.replaying`), not by separate code.
- Contact is refreshed by a zero-velocity slide after a restore (the cheapest standard way; netfox is believed to use it, not yet checked).

### Environment checks (2026-12-07)
- **Linux host:** WSL has only the `docker-desktop` distribution (no Linux shell). Docker 27.4 is installed, so a Linux container can run the Linux build. The owner should know: no native Linux machine is here.
- **Export templates:** `%APPDATA%\Godot\export_templates\` is empty. Linux and Windows exports need the 4.7.2 templates. Not downloaded yet (needs the owner's go-ahead: a large download).
- **Test peer:** `tests/support/steady_peer.gd` (`SteadyPeer`, a `MultiplayerPeerExtension`) is the line the old net checks used. Simulated latency and loss should wrap a peer the same way, counting ticks and drawing from `Dice`.

### Slice 2: the connection rules and the export presets (built, not yet tested)
- **Protocol check:** `scripts/core/net_join.gd` (`NetJoin`): `PROTOCOL := 1`, `hello()`, `accepts(data)`, `new_uuid()`, words `OK` and `REFUSED`. Handshake order: the joiner sends its hello on `peer_authenticating` and does not complete yet; the host checks it in `Net._on_hello` (`auth_callback`); on a pass the host sends `"ok"` and completes its side; the joiner completes on `"ok"` (`Net._on_host_auth`). On a mismatch the host sends `"update the game"` and disconnects; `Net._drop` keeps that reason in `farewell` (flag `_refused`) so the first screen shows it, not "The host has left the game." Standard path: `SceneMultiplayer` authentication (https://docs.godotengine.org/en/4.7/tutorials/networking/high_level_multiplayer.html).
- **Old host/join path (owner to know):** the handshake is on for `host()` and `join()` in the old mode too. Every join now waits for `"ok"`, and `auth_timeout` (3 s default) would end a stalled join. Nothing guards this; only the owner's two-machine play shows it works (owner chose hand play, option b).
- **Hidden ids:** `Net.connections` (peer id -> `{uuid, address}`), set when a hello passes, erased on disconnect. Logged to the server output with the address. Ids come from `Crypto.generate_random_bytes`, not `Dice`: a seed is known to every machine, so a seeded id would identify nobody. **Owner to confirm** this exception to rule 8.
- **Flag:** `--netserver` is not wired yet. It stays unused until the authoritative server path exists (Stage 3 Slice 3 onward), so it cannot become a second name for the old `--server` mode. `--server` is unchanged.
- **Presets (written by hand, not yet produced by Godot):** `export_presets.cfg` gains `Linux Dedicated Server` (preset 2, `build/linux/WizardServer.x86_64`, embedded pack like Windows) and `macOS Dedicated Server` (preset 3, `build/mac/WizardServer.zip`, `runnable=false`, not run; its codesign and notarization keys are guesses). The Windows server preset already existed. Godot must rewrite these; see deferred checks.
- **Not done in Slice 2:** `Seat<k>` node names (no spawn uses seat-named nodes yet; belongs with Slice 6 spawns); a person's wizard name from the AI's list (names are a later slice).
- **Compile:** `godot --headless --import` and `--quit-after 200` show no parse errors (2026-12-07).
- **Unverified:** whether the host's `send_auth` refusal reaches the joiner before the disconnect; whether `peer_authenticating` still fires on the joiner once `auth_callback` is set there. Both are checked only by the deferred checks below.
- **Compile after the fixes:** `--import` and `--quit-after 200` again, no parse errors; no line over 100 characters.

### Slice 3: the input channel and abuse limits (built, not yet tested)
- **Codec and limits:** `scripts/core/net_input.gd` (`NetInput`). A packet is `var_to_bytes` of the last `RECORDS_PER_PACKET` (4) records as `InputRecord.to_data()` dictionaries. `decode` returns null (ignored, never a kick) for: a packet over 4096 bytes, not a list, more than 4 records, a record with an unknown field, a field of the wrong kind, or a value out of range (`FIELDS` table; walk, fly, decoy in -1 to 1; buttons 0 to 7; typed at most 64 letters; cursor at most 240 points).
- **Rate:** `NetInput.Gate` admits at most 90 packets in any second (client sends 60). A packet past that disconnects the sender (`multiplayer.disconnect_peer`), logged with its uuid. Time comes from `Time.get_ticks_msec()`; nothing is random.
- **RPC:** `Net.receive_records` (`@rpc("any_peer", "call_remote", "unreliable_ordered")`). The server takes it only from a sender in `Net.connections`, from the host only. Kept in `Net.inbox` (peer id -> last records). `Net.send_records(recent)` is the client's call (its last four records). Malformed packets are logged and dropped.
- **Not yet hooked up:** nothing calls `Net.send_records` from a person's keys, and nothing reads `Net.inbox` into a wizard's pad. Both belong with Slice 5 (prediction) and the server's wizard wiring. The server does not yet run a match from these records.
- **Compile:** `--import` and `--quit-after 200`: no parse errors. No line over 100 characters.

### Slice 4: snapshots and the interpolation buffer (built, not yet tested)
- **Codec:** `scripts/core/net_snapshot.gd` (`NetSnapshot`). `encode(tick, bodies)` packs `{tick, bodies}` where `bodies` maps seat (int) to `[position, velocity]`. `decode` returns null for: a packet over 8192 bytes, no tick or bodies, a non-integer tick, more than 8 bodies, a seat that is not an integer, a body that is not two vectors, or a number that is not finite.
- **Rate:** the server sends every `SEND_EVERY` (3) ticks: 20 a second on a 60-tick simulation.
- **Buffer:** `NetSnapshot.Buffer` keeps the newest 8 snapshots, drops late or repeated ones, and `at_delay()` blends each seat between the two snapshots around the newest tick minus `DELAY_TICKS` (6 ticks, two snapshot gaps, 100 ms). Before the oldest it returns the oldest; after the newest it returns the newest and does not guess past it. A seat in only one snapshot is taken as it is.
- **Not yet hooked up:** no server sends snapshots (no timer, no wizard positions read from a match) and no client draws from `at_delay()`. The probe that feeds a buffer a moving body, and checks the blend and the edges, is deferred.
- **Compile:** `--import`, `--quit-after 200`, and a force-load of `net_snapshot.gd`, `net_input.gd` and `net_join.gd` (`scratchpad/probe/load_check.gd`): all load, no errors.

### Slice 5: the end-to-end path under --netserver (built, not yet tested)
Scope, as built: the server drives each person's wizard from the records they send; the person's own machine predicts its own wizard and corrects from the server's snapshots. Other wizards are still drawn by the existing MultiplayerSynchronizer, not from `NetSnapshot.Buffer` (the buffer is fed, `Net.snaps`, but nothing draws from it yet). Casting, strokes and chants are not yet sent to the server, so a person's spells do not work over the wire until Slice 6.
- **Server (`--netserver`):** `Net._physics_process` counts the server's ticks and every `SEND_EVERY` (3) sends each person `NetSnapshot.encode(tick, ack, WizardState.snapshot(own), bodies)`. `ack` is the last of that person's records the server applied. `Net.next_record(peer)` gives the wizard's record for a tick: the oldest unapplied record from `inbox`, or the last one applied with its edges cleared when none came. `WizardHand.take_input` uses it for a person's wizard on the server.
- **Authority:** under `--netserver` a person's wizard is driven by the server (`Wizard._enter_tree`, driver 1). `WizardNet.is_person` keeps the old answer: `is_mine` (`peer == Net.my_id()`) when the wizard has a peer id, else the old authority test (the arena's own player, peer 0). `WizardNet.is_mine` is new.
- **Client:** the arena's own player gets `peer = my_id` and authority 1 before it is shared (`arena.gd`, `_ready`, only when not the host). Each frame `Wizard._physics_process` calls `WizardPredict.step`: the keys become a record, `WizardStep.tick` runs with it, the record is kept in `Wizard.unacked` (cap 64), and `Net.send_records` sends the last four.
- **Reconcile:** `Net.receive_snapshot` (rpc from the server only) calls `WizardPredict.reconcile`: drop records up to `ack`, `WizardState.restore`, `WizardStep.refresh_contact`, replay the rest with `replaying = true`, reset interpolation, and print `client: snapped N px at input K` when the body moved (any amount above 0.01 px).
- **State moved:** `WizardState` (`scripts/wizard/wizard_state.gd`) now holds the predicted-state snapshot and restore; `tests/scene/movement_replay_test.gd` calls it instead of its own copy.
- **Synchronizer conflict (known, not fixed):** the server's MultiplayerSynchronizer still sends `velocity`, `stamina` and others to the person's own wizard, which overwrites the predicted value between snapshots. The reconcile corrects it every three ticks. Whether that is visible is for play to say.
- **Compile:** `--import` and `--quit-after 300`: no parse errors; no line over 100 characters.

### Slice 7: the waiting room and match flow (checked, reused, not rebuilt)
- `--netserver` sets `Net.dedicated`, so it takes the existing dedicated path: the server opens the lab (the waiting room) and waits. `lab.gd` starts a match only when every person in the room has touched the book (`_stepped_in`, `_start_if_all_in`), with no timer, and a server with nobody in the room does not begin. Empty seats are played by brains (`world_seats.gd`, `give_player_to_a_brain`). Nothing in `scripts/brain/` was touched, so standing order 1's reading was not needed for this slice.
- Not done: the match end returns to the waiting room, which `match_end.gd` already handles under `Net.dedicated`; it has not been checked under `--netserver` with real clients.

### Slice 8: simulated latency and loss (built, not yet tested)
- **Search (standing order 2):** no built-in network conditioner in Godot 4 (ENet exposes its own statistics only). Standard third-party options: LaggyMultiplayerPeer (a GDExtension, Godot 4.4+, a binary that needs an owner's go-ahead) and netfox's network simulator (an addon the owner set aside in `29b_server_design_note.md`). Sources: https://godotengine.org/qa/44311/simulate-network-latency-packet-between-client-server-peers and https://foxssake.github.io/netfox/latest/netfox.extras/guides/network-simulator. Neither was adopted; a small wrapper was written instead.
- **Wrapper:** `tests/support/lag_peer.gd` (`LagPeer`, a `MultiplayerPeerExtension` around the game's own peer). Delay in polls (one a frame, so 50 ms is three polls at 60 frames). Loss only on unreliable modes (ENet resends reliable packets below this line). Loss draws from a generator seeded by `Dice.salt`.
- **Switch:** `WIZARD_LAG_MS` and `WIZARD_LOSS` in the environment; `Net._lagged` wraps the peer in `host()` and `join()` only when one is set. Nothing changes without them.
- **Not verified:** the wrapper is not loaded by the main parse (it loads only when the environment sets the switch), so its parse is checked by the tests, not yet. `MultiplayerPeer.refuse_new_connections` is assumed to exist on the wrapped peer; check when run.

### Slice 6: spells as spawned puppets (NOT STARTED; the plan may be simpler than written)
Left for the morning. The planned work (every spell's cast, damage and state moved to a spawned node the server owns, seen by clients through a MultiplayerSpawner) touches every spell script, and nothing from it has been written.
- **Finding to check first:** strokes (`buttons`, `cursor`) and chant keys (`typed`, `enter`) are already in `InputRecord` and so in the packet. The server's `WizardHand.read_hand` and `use_chant_box` read them from the record, so a person's spells may already be cast on the server, and the existing `Net.send` path sets them off on the clients (chapter 11). If that holds, puppets may not be needed for the first proof. This is a hypothesis, not tested.
- **Gap found while writing Slice 5:** the predicted branch in `Wizard._physics_process` skips `WizardHand.read_hand` and `use_chant_box`, so a person's own stroke and chant box are not shown on their own screen under `--netserver`. Fixing it needs care: `read_hand` also casts, and a cast run on the client as well as the server would happen twice. Not fixed.

### Deferred checks (memory: tests wait until the Stage 3 code is finished)
- The build-first rule holds until Slice 6 is finished (or cut from the plan by the owner). Tests are the next work after that, in this order: `tests/scene/movement_replay_test.gd` (all four; the landed-restore case must go green or the snap rate will be every landing); `tests/unit/net_input_test.gd` and `tests/unit/net_snapshot_test.gd`, written from `31_new_test_suite.md`; the scripted client over `LagPeer` against a local `--netserver`; `python tools/test.py --full`.
- **Blocked, not done:** the export check (Linux and Windows exports, the macOS preset) needs the Godot 4.7.2 export templates, which the owner has not approved downloading. Linux via Docker is also the owner's choice. Nothing was downloaded.
- Slice 4: `tests/unit/net_snapshot_test.gd` (to write): round trip; decode null for oversize, wrong tick type, more than 8 bodies, a non-vector body, a NaN; buffer blends at the midpoint (exact), returns the oldest before its range and the newest after it, drops a repeated tick.
- Slice 3: `tests/unit/net_input_test.gd` (to write): round trip of records; malformed packets return null (not a list, a wrong-kind field, out of range, too big, too many records); `Gate` admits 90 in a second and refuses the 91st, admits again after 1000 ms.
- `tests/scene/movement_replay_test.gd`, all four tests (the refactor and the contact refresh are not yet run).
- Slice 2: a joiner on a matching protocol gets in; a joiner with another protocol is refused with the message; a hello that is not JSON is refused; each connected peer gets a distinct uuid in the server log.
- Export: open the export dialog (or `--export-release` once templates arrive) for the Linux, Windows and macOS server presets, let Godot rewrite `export_presets.cfg`, and diff it against the hand-written version. Run the Linux and Windows exports (Linux via Docker once the owner decides; templates need the owner's go-ahead). The macOS preset is not run.
- Old host/join with the handshake: two machines on matching protocol join; a stale build is refused with "update the game" on the first screen.
- `python tools/test.py --full` after the code list is empty.
- The gdlint run for the new `wizard_step.gd`, `net_join.gd` and the edited `net.gd` (lint is part of `--fast`). Lines were checked by hand against 100 characters.

### Sources
- Godot `CharacterBody2D` class reference: https://docs.godotengine.org/en/4.7/classes/class_characterbody2d.html (the 4.7 page; a search returned the 4.2 page at the same path, and the notes say floor getters are valid only after `move_and_slide()`).
- netfox (rollback addon): not yet read; the contact-refresh approach is from memory and must be checked at https://github.com/foxssake/netfox before it is cited.
