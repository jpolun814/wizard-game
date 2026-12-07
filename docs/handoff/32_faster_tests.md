# 32. Making the test suite faster: your job, step by step

Written 2026-12-06 for a small model (Haiku 5.5) to carry out. **Read all of this before you do anything.** Every decision is already made by the owner.
You do not design anything: you make the edits written here, in order, and run the check after each step. When something does not go as this chapter
says, **stop and ask the owner in chat** (say what you did, the exact error, what you expected). Do not guess and do not work around it.

The owner's words: "they need to be *fast*... in parallel. unit tests instead of integration tests. removing unnecessary tests. that kind of thing.
if we're starting up a world with 8 players, rather than making one player do all the things, have each player do 1/8 of the things."

Read chapter 31 (`31_new_test_suite.md`) sections 2, 3 and 4 first: its rules still bind you, except where this chapter says otherwise.

## 1. Facts measured on this machine (checked 2026-12-06; do not re-derive them)

- **Starting Godot is the biggest cost.** `godot --headless --path . -s empty.gd` (a script that quits at once) takes **5.3 s** alone. With five
  started at once each takes about **10 s**. Godot with no project starts in 0.8 s: the time goes into loading some 290 of the game's files (spell
  data, props, effect pictures) that the game's scripts preload. That is game code: **you do not touch it.**
- The old runner (`tools/test.py`) starts one Godot process for every test file: 60 processes, about **615 s of startup** out of about 1,140 s of
  work in total. Most test files test for under one second (all of `substances_laws_test` takes 0.07 s; its job took 9.1 s).
- **gdUnit4 runs several files in one process** when given several `-a` paths, one after another, and its XML report still names each file
  (`<testsuite name="dice_test" package="tests/unit">`). Measured: all 16 unit and audit files in one process take **14 s**, against 166 s as 16
  processes. All 76 tests ran.
- gdUnit4 prints `Run Test Suite: res://tests/.../x_test.gd` when it begins a file. The runner uses that line to know which file printed an error.
- gdUnit4 awaits `before()` (once per file, before its first test) and `before_test()` (before each test). **`before()` has no time limit**; a test
  function has a 300-second limit. Tests in one file run in the order they are written.
- A trial copy of the new runner (section 3, step 1) was run on the full suite: **149 s, against 236 s** for the old one, the same results except
  one (next point).
- **Packing files into one process showed a real problem.** `scene/wizard_death_test`, `test_a_dead_wizard_does_not_walk_when_handed_a_tape`,
  passes alone and failed packed: `a dead wizard asked to walk right moved -150.2 px with the tape, against -5.4 px settling with none`. Cause of
  the difference: a world opened with `state.next_seed` left at -1 takes its seed from `Dice.fresh()` (`scripts/arena/world.gd:70`), a stream of
  the whole process, so the world depends on how many worlds were opened before it in the same process. Step 2 fixes the cause for every test.
  The failure itself (a dead wizard moving 150 px when handed a walk, in some world) may be a real game bug: step 2 says what to do about it.
- Where the time goes after packing (trial run): the soak (9 jobs of about 40 s each, eight AI brains thinking) is about 45% of all work. The
  spell layer was the next biggest: 21 files that cast every spell **three times over** (`spell_cast_test`, the seven `spell_effects_<school>_test`
  copies and the eight `spell_cleanup_*_test` copies each open a fresh room and cast every spell again).
- Small things that are **not worth changing** (measured): the creature test (2.4 s), the stamina test (2.7 s), the terrain test (1.1 s). Leave them.

## 2. What you may change in this job

- `tools/test.py`.
- Everything in `tests/static/`, `tests/unit/`, `tests/audit/`, `tests/scene/`, `tests/spells/`, `tests/determinism/`, `tests/soak/`, and
  `tests/support/suite_*.gd`.
- `docs/handoff/31b_bugs_found.md` (to log a finding) and this chapter (only its section 7, your report).
- **Nothing in `scripts/`.** Nothing in `addons/`. Not `CLAUDE.md`, not `docs/handoff/07_testing.md`, not the pre-commit hook, not `.github/`.
- No git command that changes anything (no `commit`, `checkout`, `reset`, `stash`, `restore`, `clean`, `apply`). Read-only git only.

The rule "never loosen a test" still holds: **every rule a test checks today must still be checked after your change, with the same bar or a
stricter one.** What you remove is repeated setup and repeated casting, never a check. Section 6 lists every check that exists today and where it
lives afterwards: tick each one off.

## 3. The steps: do them in order, one at a time

After each step: run its **check**, then `python tools/test.py` once, and write in your report the total time and which jobs are red. Before you
start, run `python tools/test.py` once and write down its summary. Today these are red, and they are not yours to fix: `static/american_spelling`,
`static/credits_audit`, `static/resources_exist`, `static/sounds_audit`, `lint/gdlint`, `audit/spell_facts_test`, `audit/spell_sounds_test`,
`audit/states_test`. If anything else is red before you start, stop and tell the owner.

---

### Step 1: pack many test files into one Godot process (`tools/test.py`)

Make these seven edits to `tools/test.py` with the Edit tool, exactly as written. The code was run as a trial and works.

**Edit 1a.** Below the `SHARDS = {...}` block (it ends with a line `}`), add:

```python
# Starting Godot with this project costs about 10 seconds (5.3 s alone, about 10 s with five at once: it loads some 290 files before any test
# runs), and most test files take under a second. So the files of a layer are PACKED: one Godot process runs several files, one after another
# (gdUnit4 takes several -a paths, and its XML still names each file, so each file keeps its own verdict). This says how many processes each
# layer's files are packed into. A layer not named here, and every shard, runs one process per file. docs/handoff/32_faster_tests.md says why.
PACKS = {"unit": 1, "audit": 1, "scene": 2, "spells": 4, "determinism": 1}
STARTUP_SECONDS = 10  # what starting one Godot process costs, for ordering the jobs (measured 2026-12-06)
SUITE_STARTED = re.compile(r"Run Test Suite: (res://\S+?\.gd)")  # the line gdUnit4 prints when it begins a file
```

(`"spells": 4` is for now, while the spell layer has 21 files. Step 4 lowers it.)

**Edit 1b.** In `class Job`, replace these two lines:

```python
        self.kind = kind  # "static", "lint" or "gd"
        self.path = path  # the file the job runs
```

with:

```python
        self.kind = kind  # "static", "lint", "gd" or "pack"
        self.path = path  # the file the job runs (None for a pack)
        self.members = []  # a pack's file jobs, in the order they run
```

**Edit 1c.** In `run_job`, in the last branch (`else:`, the gdUnit4 one), replace:

```python
        reports = run_dir / "reports" / safe
        res = "res://" + job.path.relative_to(ROOT).as_posix()
        argv = [
            GODOT, "--headless", "--fixed-fps", "60", "--path", str(ROOT), "-s", "-d",
            "res://addons/gdUnit4/bin/GdUnitCmdTool.gd", "-a", res, "-c", "-rd", str(reports), "--ignoreHeadlessMode",
        ]
        code, hung = run_process(argv, env, log_file, ROOT)
```

with:

```python
        reports = run_dir / "reports" / safe
        code, hung = run_process(gdunit_argv([job], reports), env, log_file, ROOT)
```

**Edit 1d.** Directly above `def read_report(job, reports, code):`, add these four functions:

```python
def res_path(job):
    return "res://" + job.path.relative_to(ROOT).as_posix()


def gdunit_argv(jobs, reports):
    """The command that runs these test files in one Godot process, one after another, in the order given."""
    argv = [GODOT, "--headless", "--fixed-fps", "60", "--path", str(ROOT), "-s", "-d", "res://addons/gdUnit4/bin/GdUnitCmdTool.gd"]
    for job in jobs:
        argv += ["-a", res_path(job)]
    return argv + ["-c", "-rd", str(reports), "--ignoreHeadlessMode"]


def make_packs(jobs, alone):
    """Puts the files of each layer named in PACKS into that many packs (one Godot process each). Which file goes in which pack follows the
    files' names alone (round robin over the sorted names), never their measured times: the same files always run together and in the same
    order, so a run comes out the same every time. A pack of one file is just that file's own job."""
    if alone:
        return list(jobs)
    out = []
    for layer in LAYER_ORDER:
        mine = [j for j in jobs if j.layer == layer]
        packable = [j for j in mine if j.kind == "gd" and not j.env and PACKS.get(layer, 0) > 0]
        out.extend(j for j in mine if j not in packable)
        count = min(PACKS.get(layer, 0), len(packable))
        if count == 0:
            continue
        packs = [Job(layer, "%s/pack%d" % (layer, i + 1), "pack", None) for i in range(count)]
        for index, job in enumerate(sorted(packable, key=lambda j: j.name)):
            packs[index % count].members.append(job)
        for pack in packs:
            out.extend(pack.members if len(pack.members) == 1 else [pack])
    return out


def run_pack(pack, run_dir, seed, ignored):
    """Runs every file of a pack in one Godot process and gives each file its own verdict, as if it had run alone.

    If the process gave no report (a script error stopped Godot at its debugger, or it was killed as hung), the files have no verdicts. Then
    every file that did not hang is run in a process of its own, as --alone does, so each gets its own verdict and the one at fault is named
    by its own job. That is not a retry: nothing in the first process gave a verdict, and a red file stays red."""
    started = time.time()
    safe = re.sub(r"[^A-Za-z0-9_.-]", "_", pack.name)
    log_file = run_dir / "logs" / (safe + ".log")
    env = dict(os.environ)
    env["WIZARD_SEED"] = str(seed)
    env["WIZARD_CHECK"] = "1"
    appdata = run_dir / "appdata" / safe
    appdata.mkdir(parents=True, exist_ok=True)
    env["APPDATA"] = str(appdata)  # one empty save folder for the pack: a file that writes a save must clean it up (chapter 32)
    reports = run_dir / "reports" / safe
    code, hung = run_process(gdunit_argv(pack.members, reports), env, log_file, ROOT)
    text = ANSI.sub("", log_file.read_text(encoding="utf-8", errors="replace"))
    by_res = {res_path(m): m for m in pack.members}
    files = sorted(reports.rglob("results.xml"))
    if hung or code == -8 or not files:
        begun = SUITE_STARTED.findall(text)
        stuck = by_res.get(begun[-1]) if (hung and begun) else None
        if stuck is not None:
            stuck.problems.append("hung: no output for %d seconds (it was running in %s: see that log)" % (HANG_SECONDS, pack.name))
            stuck.log = str(log_file)
        elif hung:
            for m in pack.members:
                m.problems.append("hung before any file began, in %s: read its log" % pack.name)
                m.log = str(log_file)
        if not hung or stuck is not None:
            for m in pack.members:
                if m is not stuck:
                    run_job(m, run_dir, seed, ignored)
        pack.seconds = time.time() - started
        return
    root = ET.parse(files[-1]).getroot()
    for suite in root.iter("testsuite"):
        member = by_res.get("res://%s/%s.gd" % (suite.get("package", ""), suite.get("name", "")))
        if member is None:
            continue  # (gdUnit4 names every file it ran; a name it made up is not one of ours)
        member.seconds = float(suite.get("time", "0") or 0)
        for case in suite.iter("testcase"):
            member.tests += 1
            for kind in ("failure", "error"):
                node = case.find(kind)
                if node is not None:
                    message = " ".join((node.text or node.get("message") or "").split())
                    member.problems.append("%s: %s" % (case.get("name"), message[:300]))
    # An engine or script error belongs to the file that was running when it was printed. One printed before the first file began (while
    # Godot started) belongs to every file of the pack.
    current = None
    for line in text.splitlines():
        found = SUITE_STARTED.search(line)
        if found:
            current = by_res.get(found.group(1))
            continue
        for error in error_lines(line, ignored):
            for m in ([current] if current is not None else pack.members):
                if sum(p.startswith("engine or script error") for p in m.problems) < 5:
                    m.problems.append("engine or script error: " + error)
    for m in pack.members:
        m.log = str(log_file)
        if m.tests == 0:
            m.problems.append("the suite ran no test at all (it did not load, or it has no test): read %s" % log_file)
    if code != 0 and not any(m.problems for m in pack.members):
        for m in pack.members:
            m.problems.append("gdUnit4 exit code %d with no failed test: read the log" % code)
    pack.seconds = time.time() - started
```

**Edit 1e.** In `order_by_cost`, replace its last line:

```python
    return sorted(jobs, key=lambda j: -times.get(j.name, GUESS.get(j.layer, 30))), times
```

with:

```python
    def cost(j):
        if j.kind == "pack":  # a pack costs one start of Godot and the time of its files (a file's time, once packed, is its tests' own)
            return STARTUP_SECONDS + sum(times.get(m.name, GUESS.get(m.layer, 30)) for m in j.members)
        return times.get(j.name, GUESS.get(j.layer, 30))
    return sorted(jobs, key=lambda j: (-cost(j), j.name)), times
```

**Edit 1f.** In `main`, below the line `ap.add_argument("--list", action="store_true")`, add:

```python
    ap.add_argument("--alone", action="store_true", help="run every file in a Godot process of its own (slower: to check no file leaves something behind)")
```

**Edit 1g.** In `main`, replace this block:

```python
    ordered, times = order_by_cost(jobs)
    print("Running %d jobs, %d at a time, seed %d. Logs: %s" % (len(jobs), args.workers, args.seed, run_dir))
    started = time.time()
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as pool:
        futures = {pool.submit(run_job, j, run_dir, args.seed, ignored): j for j in ordered}
        for done in concurrent.futures.as_completed(futures):
            done.result()  # (a crash in this script is not hidden)
            j = futures[done]
            print("  %s  %-40s %5.1fs" % ("FAIL" if j.problems else "ok  ", j.name, j.seconds), flush=True)
```

with:

```python
    ordered, times = order_by_cost(make_packs(jobs, args.alone))
    processes = sum(1 for j in ordered if j.kind in ("gd", "pack"))
    print("Running %d jobs (%d Godot processes), %d at a time, seed %d. Logs: %s" % (len(jobs), processes, args.workers, args.seed, run_dir))
    started = time.time()
    with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as pool:
        futures = {pool.submit(run_pack if j.kind == "pack" else run_job, j, run_dir, args.seed, ignored): j for j in ordered}
        for done in concurrent.futures.as_completed(futures):
            done.result()  # (a crash in this script is not hidden)
            j = futures[done]
            if j.kind == "pack":
                print("  ----  %-40s %5.1fs  (%d files in one process)" % (j.name, j.seconds, len(j.members)), flush=True)
                for m in j.members:
                    print("  %s    %-38s %5.1fs" % ("FAIL" if m.problems else "ok  ", m.name, m.seconds), flush=True)
            else:
                print("  %s  %-40s %5.1fs" % ("FAIL" if j.problems else "ok  ", j.name, j.seconds), flush=True)
```

**Edit 1h.** In the docstring at the top of `tools/test.py`, below the line that starts `    python tools/test.py --workers 3`, add:

```
    python tools/test.py --alone          every test file in a Godot process of its own (slower; to check that no file leaves something behind for the next)
```

And in the docstring's "What it guarantees" list, change the first item to:

```
- Every Godot process gets its own empty save folder (APPDATA is pointed at a folder of its own), so a test can never touch the person's real saves.
  The files of a pack share one process and one save folder: a file that writes a save cleans it up after itself.
```

**Check 1:**
1. `python -I -c "import ast,sys; ast.parse(open('tools/test.py',encoding='utf-8').read())"` prints nothing (the file parses).
2. `python tools/test.py --list` prints the same 71 job names as before you started (packing does not change the list).
3. `python tools/test.py --fast` runs. Its first line says how many Godot processes. You see `----  unit/pack1` and `----  audit/pack1`, with each
   file under them. The same audits are red as before.
4. `python tools/test.py`: expect about 150 s. `scene/wizard_death_test` may now be red (section 1 says why). Step 2 is for that. Every other
   result must be the same as before you started. If any other file changed from ok to FAIL or the other way, stop and tell the owner.
5. `python tools/test.py unit/dice_test` runs that one file alone (a pack of one is a plain job). Check it works.

---

### Step 1b: the everyday run plays three soak biomes; `--full` plays all nine (`tools/test.py`)

**The owner's decision (2026-12-06):** the soak stays, because it is the only test of the AI and of a whole match. The everyday run
(`python tools/test.py`) plays only the three biomes with their own physics: `portals`, `ocean`, `sky`. A full run (`python tools/test.py --full`)
plays all nine, before a commit or at the end of a big job. Nothing else about the soak changes: the same frames, the same 20-second stuck bar,
the same checks.

**Edit 1b-1.** Directly below the `SHARDS = {...}` block (above the `PACKS` lines you added in edit 1a), add:

```python
# The shard values the everyday run plays; --full plays every value in SHARDS. The owner, 2026-12-06: the soak is the only test of the AI and of a
# whole match, and it is about half of all the work, so the everyday run plays the three worlds with laws of their own and a full run (before a
# commit, or at the end of a big job) plays all nine. Nothing about the soak's bars changes.
EVERYDAY_SHARDS = {
    "soak/biome_soak_test": ["portals", "ocean", "sky"],
}
```

**Edit 1b-2.** Replace the line `def find_jobs():` with `def find_jobs(full):`, and inside it replace:

```python
            if base in SHARDS:
                variable, values = SHARDS[base]
                for value in values:
```

with:

```python
            if base in SHARDS:
                variable, values = SHARDS[base]
                if not full:
                    values = EVERYDAY_SHARDS.get(base, values)
                for value in values:
```

**Edit 1b-3.** In `main`, below the `--alone` line you added in edit 1f, add:

```python
    ap.add_argument("--full", action="store_true", help="play every soak biome (the everyday run plays three): before a commit, or at the end of a big job")
```

and replace `jobs = choose(find_jobs(), args)` with `jobs = choose(find_jobs(args.full), args)`.

**Edit 1b-4.** In the docstring at the top, below the `--alone` line you added in edit 1h, add:

```
    python tools/test.py --full           also the six soak biomes the everyday run leaves out (before a commit, or at the end of a big job)
```

**Check 1b:**
1. `python tools/test.py --list --layer soak` prints three jobs: `[portals]`, `[ocean]`, `[sky]`.
2. `python tools/test.py --list --layer soak --full` prints nine.
3. `python tools/test.py`: write the total time. `python tools/test.py --full`: write the total time. Both in your report.
4. A single biome still runs by name: `python tools/test.py --full jungle` runs `soak/biome_soak_test[jungle]`.

From here on, wherever this chapter says "run `python tools/test.py`", run it as written (the everyday run), and in step 7 run each seed with
`--full` as well.

---

### Step 2: every scene starts from the seed, and every scene is freed (`tests/support/suite_room.gd`)

Two causes, fixed once in the one helper every test uses to open a scene:
- A world opened with `state.next_seed` at -1 takes a seed that depends on what ran before in the same process (section 1). Chapter 31, rule 4:
  "Same every time. Start from the seed."
- `SuiteRoom.open` makes a host that lives until its whole test FILE ends, unless the test frees it. `wizard_death_test` opens a world in each
  of its two tests and frees neither, so its second test runs with two worlds in the tree (`SpellTargets.wizards(get_tree())` then finds the
  wizards of both). gdUnit4's own way to free a thing when the test that made it ends is `auto_free(thing)`: use it.

Replace the whole function `open` in `tests/support/suite_room.gd` with:

```gdscript
## Makes a host as a child of `test` (a test file, a GdUnitTestSuite), has it show `scene_path`, and waits until the scene is up. `state` is the
## match it plays (leave empty for a fresh one; set `state.first_biome`, `level` and the like before calling).
##
## Every scene starts from the runner's seed, whatever ran before it in the same Godot process (the runner packs many test files into one
## process: docs/handoff/32_faster_tests.md): the dice of the whole process are reset to the seed (`Dice.reset`, which is there for tests), and a
## world whose seed was not set by the test is the seed's own world. The host is freed when the test that opened it ends (gdUnit4's
## `auto_free`); opened in `before()`, it is freed when the file ends.
static func open(test: Node, scene_path: String, state: MatchState = null) -> MatchHost:
	var seed_value := OS.get_environment("WIZARD_SEED").to_int()
	Dice.reset(seed_value)
	var host := MatchHost.new()
	if state != null:
		if state.next_seed < 0:
			state.next_seed = seed_value
		host.state = state
	test.add_child(host)
	if test.has_method("auto_free"):
		test.auto_free(host)
	host.go(scene_path)
	await frames(test, 2)  # (the host shows the scene once the frame is over, and the scene readies itself in the next)
	return host
```

Also update the file's top comment: replace the line
`## When the test is over the host is freed with its test (it is a child of it); call `host.queue_free()` to end a scene sooner.`
with
`## When the test that opened it is over the host is freed (auto_free); call `host.queue_free()` to end a scene sooner.`

**Check 2:**
1. `python tools/test.py scene spells soak determinism`. Every file must give the same verdict as before step 1, except `wizard_death_test`
   (next point). If another file changed verdict, the change of seed made a different world for it: run it with `--alone` too. If it is red
   both ways, it is a finding (log it in `31b_bugs_found.md`, chapter 31 section 7 says how). If you cannot tell, ask the owner.
2. `python tools/test.py scene` and `python tools/test.py scene --alone` must give **the same verdict for every file**. Run both and compare.
   A file that differs between the two is leaving something behind for the next file, or taking something from the one before: find what
   (an autoload field it sets and does not set back, as the soak sets `Net.dedicated` in `before_test` and back in `after_test`; a save it writes
   and does not delete). Fix it in the TEST, never in the game. If you cannot find it, ask the owner.
3. `python tools/test.py --seed 2 scene` and `--seed 3 scene`: same verdicts packed and `--alone` on each seed.
4. **The dead wizard.** Whatever `wizard_death_test` does now, add an entry to `docs/handoff/31b_bugs_found.md` titled
   `scene/wizard_death_test (a dead wizard moved 150 px when handed a walk)` with: found 2026-12-06 by the reviewer, the exact text
   `a dead wizard asked to walk right moved -150.2 px with the tape, against -5.4 px settling with none`, that it was seen in a graveyard world whose
   seed came from `Dice.fresh()` (unknown which), state `open`. Then run `python tools/test.py wizard_death --seed N` for N = 1 to 10 and write in
   the entry which seeds fail. If none fails, write "not reproduced on seeds 1 to 10". Do not change the test's bar.

---

### Step 3: delete `tests/scene/special_worlds_test.gd`

It opens the worlds `portals`, `ocean` and `sky` for 300 frames and checks they open with no error and a wizard at a position that is a number.
The soak (`tests/soak/biome_soak_test.gd`) already opens those three worlds as `soak/biome_soak_test[portals]`, `[ocean]`, `[sky]`, for 1,800 frames,
and checks all of that and more: 8 wizards, every one played by a brain, no position or stamina that is not a number, no wizard far outside the
world, no script error. Nothing is lost.

Delete `tests/scene/special_worlds_test.gd` and `tests/scene/special_worlds_test.gd.uid` (if it exists) with `rm`.

**Check 3:** `python tools/test.py --list` no longer has `scene/special_worlds_test`; `python tools/test.py --layer soak` has `[portals]`,
`[ocean]` and `[sky]`, all ok on seed 1.

---

### Step 4: cast every spell once, not three times (`tests/spells/every_spell_test.gd`)

Today three sets of files each open a fresh waiting room for every spell, cast it, and watch it:

| Files | What it checks for each spell | Watches |
|---|---|---|
| `spell_cast_test.gd` | its own picture casts THAT spell (`cast_made` names it); it is paid for (stamina or max stamina dropped), except a spell with a `heal` line; it asks for a sound | 20 frames |
| `spell_effects_<school>_test.gd` (7 copies, one per school) | it DOES something within the watch (a node added to the arena, or the caster paid, or the caster got a new state); every state in its `applies` shows on the rival in front or on the caster | 90 frames, or for a spell with `applies`: its time + 3 s, at most 600 |
| `spell_cleanup_<school>_test.gd` (7 copies) and `spell_cleanup_long_test.gd` | once its time + 5 s is up, nothing it made is left in `shots`, `clouds` or `fires`, unless it is in `lasting` | its time + 5 s; the school files skip a spell over 600 frames and the long file runs those 8 at up to 2,400 |

One cast can answer all of them: cast once, watch for the longest of the three windows, and note everything on the way. You write ONE new file,
`tests/spells/every_spell_test.gd`, and then delete the 16 old ones. The rules and bars stay exactly the same (section 6 lists each).

**How the file is built.** In `before()` (runs once, before the file's first test, with no time limit) it casts every spell, each in a waiting
room of its own as today, and stores what it saw in a dictionary `seen`, one entry per spell. Then six test functions each read `seen` and assert
one rule over every spell. That gives six named verdicts instead of one long one, and each test still collects every problem and asserts once.

Build it like this. Copy, do not retype, wherever it says copy.

1. Start the file with `extends GdUnitTestSuite` and a `##` header comment: the layer (spells), that every spell is cast ONCE in a room of its own
   and watched for the longest window any of its checks needs, and the six rules (copy each rule's wording from the header comments of the three
   old files). Say "Rules, not numbers" and "A failing line names the spell", as the old headers do.
2. Constants: copy `SETTLE_FRAMES := 90`, `NEEDS_A_RIVAL`, `NEEDS_A_CEILING`, `SETTLE_BEFORE_MOVE := 10`, `GROUPS := ["shots", "clouds", "fires"]`
   from the old files. Add:
   ```gdscript
   const AFTER_CAST_FRAMES := 20  # (spell_cast_test.gd: the cast is left to work this long at the least)
   const WATCH_FRAMES := 90       # (spell_effects: the shortest watch for "it does something")
   const MAX_FRAMES := 2400       # 40 seconds of game time: the longest spell (Decoy, 24 s) plus its 5 (spell_cleanup_long_test.gd)
   ```
3. Which spells: one function that reads the schools to cast from the environment, like the soak's `_biomes()`, so the runner can split the file
   by school later if it is too slow:
   ```gdscript
   ## The schools this job casts: all of them, unless the runner names some in SUITE_SCHOOLS (comma-separated, e.g. "Fire,Water"), to split
   ## this file into several jobs (tools/test.py, SHARDS).
   func _spells_to_try() -> Array[String]:
   	var named := OS.get_environment("SUITE_SCHOOLS")
   	var schools := named.split(",") if named != "" else PackedStringArray()
   	var names: Array[String] = []
   	for spell_name: String in SpellData.spells:
   		if schools.is_empty() or schools.has((SpellData.spells[spell_name] as Spell).school):
   			names.append(spell_name)
   	names.sort()
   	return names
   ```
4. Copy these functions unchanged from `spell_effects_water_test.gd` (its `_seconds_of` is the one with the `frozen` line, which is right for every
   school): `_seconds_of`, `_all_under`, `_made_by`, `_clear_side`, `_reach_of`. Copy `_in_a_group` from `spell_cleanup_fire_test.gd`.
5. Write `_watch(spell_name) -> Dictionary`, built from `_watch` in `spell_effects_water_test.gd`, with these changes and nothing else:
   - **The window.** `var frames := ceili((_seconds_of(spell) + 5.0) * 60.0)` (the cleanup window, the longest of the three), then
     `frames = clampi(frames, WATCH_FRAMES, MAX_FRAMES)`. If `_seconds_of(spell) + 5.0` is over `MAX_FRAMES / 60.0`, set `"cleanup_ran": false`
     in the result (the cleanup check then lists it as not judged, as the old files did).
   - **From `spell_cast_test.gd` `_cast`:** connect `arena.casting.cast_made` (only casts `by == wizard` count) and `caster.misfired`, exactly as there;
     around the cast, `Sfx.heard.clear()`, `Sfx.recording = true`, cast, `Sfx.recording = false`; right after the cast, note
     `"paid"` (stamina or max stamina below what it was) and `"sounds"` (`Sfx.heard.size()`), exactly as there.
   - **The rival.** Keep the effects file's rule for who stands in front (a rival for `NEEDS_A_RIVAL` and for any spell with `applies`, with
     `rival.brain = null`, the oil side from `_clear_side`). That is a superset of what the cast and cleanup files did. If the cleanup verdict of a
     spell changes because of the rival, ask the owner.
   - **"made something"** is judged on the first `WATCH_FRAMES` frames only if the spell has no `applies`, and on the effects file's window
     (`clampi(ceili((_seconds_of(spell) + 3.0) * 60.0), WATCH_FRAMES, 600)`) if it has: keep a counter of frames and only set `made = true` from the
     node count while `frame < that window`. (The old check had exactly that window; a longer one would be a looser check.)
   - **States** are collected over the same window as "made", as in the effects file.
   - **The caster's own checks of the effects file** (after its loop: the caster paid, or the caster is in a new state, makes `made` true) are
     done on the frame where that same window ENDS, not after the whole cleanup window: by then stamina may have grown back, and the check would
     differ from today's. Put them inside the frame loop under `if frame == effects_window - 1:`.
   - **Remove** the leftover `if (spell_name == "Frostbolt") ...` block of the water file: it collects positions into a list nothing reads.
   - **Cleanup.** Before the cast, note the instance ids in `GROUPS` (as `spell_cleanup_fire_test.gd` does with `before`). Every frame of the whole
     window, add new nodes in `GROUPS` to `made_nodes` (as there). After the window, build `"left"` and `"lasting"` exactly as there.
   - Free the room at the end (`host.queue_free()` then one frame), as all three do.
   - Return: `{"cast": [...], "misfires": n, "paid": bool, "sounds": n, "made": bool, "states": {...}, "cleanup_ran": bool, "left": [...], "lasting": bool}`.
6. `before()`:
   ```gdscript
   var seen := {}  # spell name -> what _watch saw (filled once, in before(); every test reads it)


   func before() -> void:
   	for spell_name in _spells_to_try():
   		print("PROGRESS casting %s" % spell_name)  # (the runner kills a job whose log is silent for five minutes)
   		seen[spell_name] = await _watch(spell_name)
   ```
7. The six tests. Each loops over `seen`, collects problems with the SAME message text the old file used, and asserts once with
   `assert_array(problems).override_failure_message("%d of %d spells ...:\n  %s" % [...]).is_empty()`:
   - `test_every_spells_own_picture_casts_that_spell`: not `seen[s]["cast"].has(s)` is a problem (message from `spell_cast_test.gd`).
   - `test_every_spell_cast_is_paid_for`: for a spell that was cast and has `heal == ""`, not `"paid"` is a problem.
   - `test_every_spell_cast_asks_for_a_sound`: for a spell that was cast, `"sounds" == 0` is a problem.
   - `test_every_spell_does_something`: not `"made"` is a problem (message from the effects files).
   - `test_every_spell_puts_on_the_states_its_data_says`: for each state in `spell.applies` not in `"states"`, a problem; keep the
     `Fight or Flight` rule from `spell_effects_blood_test.gd` with its comment, unchanged.
   - `test_every_spell_cleans_up_after_its_time`: for a spell with `"cleanup_ran"` and `"left"` not empty and not `"lasting"`, a problem (message
     from the cleanup files). Spells with `"cleanup_ran" == false`: print them as `SKIPPED (longer than 40 s)` as the old files did.
   - Each test first asserts `seen.size() > 0` with the message "no spell was cast: the setup is empty" (chapter 31, rule 9).
8. Delete the 16 old files and their `.uid` files: `spell_cast_test`, the 7 `spell_effects_*_test`, the 7 `spell_cleanup_<school>_test`, and
   `spell_cleanup_long_test`. Do it only after check 4.1 below passes.
9. In `tools/test.py`, change `"spells": 4` in `PACKS` to `"spells": 2`.

**Check 4:**
1. Before deleting the old files: `python tools/test.py spells` with both the old files and the new one there. Every spell that is a problem in an
   old file must be a problem in the new file's matching test, and the other way round. Compare the lists line by line and write both in your
   report. If they differ, stop and ask the owner. Do not delete the old files until they match.
2. After deleting: `python tools/test.py spells`, then with `--seed 2`. Write the time of `spells/every_spell_test` in your report. **If that one
   file takes more than 60 s**, split it by school: add a line to `SHARDS` in `tools/test.py`:
   `"spells/every_spell_test": ("SUITE_SCHOOLS", ["Fire,Water,Air", "Earth,Flora,Shadow,Blood"]),` and run again. (A shard is never packed; that is fine.)
3. `python tools/test.py`: write the total time.

---

### Step 5: worlds with 8 wizards: one world per file, each wizard doing its own part

The owner's request, as stated: "if we're starting up a world with 8 players, rather than making one player do all the things, have each
player do 1/8 of the things."

Three scene files open a whole world, with eight wizards whose brains think every frame (a brain is the costly part of a frame: the soak runs at
about the speed of real time because of them). None of these files tests a brain (the soak does that). So:
- **Open the world once per file, in `before()`**, not in every test.
- **Turn the brains off** in these files once the world is open: for every wizard but the one a test is about, `wizard.brain = null`. The spell
  files already do this (`rival.brain = null`) to make a wizard stand still. Write a one-line comment why: "(no brain thinks: this file tests the
  world's rules, not the AI; the soak tests the AI)".
- **Give each test its own wizard** from `SpellTargets.wizards(get_tree())`, by index (wizard 1 for this test, wizard 2 for that one), so no test
  finds a wizard another test already used.
- **Wait for the thing, with a cap that fails the test**, not a fixed number of frames: e.g. wait until `match_end.won` is true, at most 300
  frames, then assert it.

Do it file by file, and run the file after each:

1. `tests/scene/wizard_death_test.gd`: in `before()`, open the graveyard world once (as `_person()` does now), turn every brain off, store the world.
   Test 1 (`dead and says so once`) uses one rival wizard (not the person's: a person's death may end the match). Test 2 (`does not walk`) uses
   another rival. Each sets `infinite_time = 0.0` and `ledger.armed = false` on its own wizard, as `_person()` does today. The bars stay exactly
   as they are (`deaths == 1`; walked within settling + 1.0 px).
2. `tests/scene/match_rules_test.gd`: the first test reads `MatchState.STAGES` and needs no world: leave it as it is. The win test opens the
   world once in `before()` (with brains off), beats every rival as today, then waits until `match_end.won` (cap 300 frames) and asserts as today.
   It is the only world test in this file, so `before()` only saves time if you add the page test below to this file.
   **Add the page test that chapter 31 asked for and is missing** ("Not covered yet: a page picked up by a wizard", says the file's header):
   a page on the floor is picked up by a wizard standing on it and that wizard's `ledger.count()` rises. Read `scripts/arena/world_pages.gd` first.
   Use its own wizard (not the person's, and not one the win test beats: write the win test LAST in the file, since tests run in the order
   written, and have it beat every rival including the page test's). If you cannot find how to put a wizard on a page, ask the owner.
3. `tests/scene/screens_load_test.gd`: it opens a world in two tests. Open it once in `before()` and have both tests use that one world. The
   other screens (menu, lab, ...) stay as they are.

**Check 5:** `python tools/test.py scene` and `python tools/test.py scene --alone`, both with `--seed 1` and `--seed 2`: the same verdict for every
file. Write the time of each of the three files before and after.

---

### Step 6: small tidying

1. Move `tests/scene/controls_test.gd` (and its `.uid`) to `tests/unit/`: it opens no scene, it only reads `InputMap`, so it belongs in the fast
   layer that `--fast` and the pre-commit hook run. Change its header's first line to say `Layer: unit`. Run `python tools/test.py controls`.
2. Nothing else. Do not shorten frame counts or waits in other files: section 1 shows they cost a second or two in all.

---

### Step 7: measure, three seeds, and report

1. `python tools/test.py --full`, `python tools/test.py --full --seed 2`, `python tools/test.py --full --seed 3`, and once `python tools/test.py`
   (the everyday run). Copy each summary into your report. (Seeds 2 and 3 have one known red soak biome each, `portals` and `mountains`: the
   Rival3 entry in `31b_bugs_found.md`. Seed 2's `portals` is in the everyday run, so the everyday run on seed 2 is red for that known reason.)
2. `python tools/test.py --alone` once. Copy its summary. Every file must have the same verdict as in the packed run of the same seed. If one
   differs, it is a leak (step 2, check 2): find and fix it in the test, or ask the owner.
3. `python tools/test.py --workers 4`, then `--workers 6`. Write each total time. **Do not change the default** (5): the owner decides.
4. Fill in section 7 below.

## 4. What NOT to do (each was considered and refused)

- **Do not touch `scripts/`** to make Godot start faster (the preloads). It is game code, and Warmup and the preloads are there on purpose.
- **Do not change the soak's bars** (`FRAMES`, `STUCK_FRAMES`, `NODE_CEILING`) or which biomes the everyday run plays (step 1b, the owner's
  decision). Do not drop the soak.
- **Do not cast several spells at once in one room or one world.** It saves little (each spell's own simulation still runs every frame, and
  only the room setup, about 0.2 s, is saved), and spells that meet obey the world's laws (water puts out fire), which would mix up verdicts.
  The owner's "each wizard does 1/8 of the things" is done in step 5, where wizards do not cast.
- **Do not raise `--workers` by default**, and do not set `HANG_SECONDS` lower.
- **Do not pack the soak or any shard**: each shard needs its own environment value.
- **Never make a pack retry a test.** When a pack gives no report, `run_pack` runs its files one by one; that is the only second run there is,
  and it exists only because the first gave no verdicts at all.

## 5. When something goes wrong

- `Identifier "X" not declared` in a log after you add a file: the runner imports by itself when a script is newer than Godot's class list.
  If it still happens, run `"$GODOT" --headless --path . --import` once (chapter 31, section 2).
- A pack's log is shared by all its files: open it and search for `Run Test Suite: res://tests/.../the_file.gd` to find the part of one file.
- A file is red packed and green alone (or the other way round): it is a leak between files. Step 2, check 2.
- A whole pack gives "hung before any file began": Godot did not start. Run one file of it alone (`python tools/test.py its_name`) and read the log.

## 6. Every check that exists today, and where it lives after this job (tick each in your report)

| Check (today) | Today in | After |
|---|---|---|
| every spell's picture casts that spell | `spells/spell_cast_test` | `spells/every_spell_test`, `test_every_spells_own_picture_casts_that_spell` |
| every cast is paid for (not a heal) | `spells/spell_cast_test` | `every_spell_test`, `test_every_spell_cast_is_paid_for` |
| every cast asks for a sound | `spells/spell_cast_test` | `every_spell_test`, `test_every_spell_cast_asks_for_a_sound` |
| every spell does something | `spells/spell_effects_<school>_test` (7) | `every_spell_test`, `test_every_spell_does_something` |
| every spell puts on the states its data says | `spells/spell_effects_<school>_test` (7) | `every_spell_test`, `test_every_spell_puts_on_the_states_its_data_says` |
| every spell cleans up after its time | `spells/spell_cleanup_*_test` (8) | `every_spell_test`, `test_every_spell_cleans_up_after_its_time` |
| the special worlds open with a wizard at a valid place | `scene/special_worlds_test` | `soak/biome_soak_test[portals]`, `[ocean]`, `[sky]` |
| controls bound to their keys | `scene/controls_test` | `unit/controls_test` |
| a dead wizard is dead, says so once, does not walk | `scene/wizard_death_test` | same file, one world, two rivals |
| last one standing wins | `scene/match_rules_test` | same file, one world, written last |
| a page is picked up (NEW: chapter 31 asked for it) | (missing) | `scene/match_rules_test` |
| every other file | (its file) | unchanged, packed |

## 7. Your report

State at the end of this job (2026-12-07). Every step is done. The owner made both open decisions (cleanup, death test; see the 31b entries).

- Seams added in `scripts/`: none. Nothing in `scripts/`, `addons/`, `CLAUDE.md`, `07_testing.md`, the hooks or `.github/` was changed. No git command that changes anything was run.
- Step 1 (packing): full run 217 s before (baseline, 8 of 71 red: the eight named in section 3), 151 s after packing. The verdict change the chapter predicted was `scene/wizard_death_test`; step 2 fixed it (below). `python tools/test.py --list` gives 71; `unit/dice_test` runs alone.
- Step 1b (everyday soak): the everyday run plays `[portals]`, `[ocean]`, `[sky]`; `--full` plays nine; `--full jungle` runs `soak/biome_soak_test[jungle]` (ok). Measured at that point: everyday 114 s, `--full` 152 s.
- Step 2 (seeds, freed scenes): `SuiteRoom.open` now resets the dice to the runner's seed and frees its host with the test (`auto_free`). Leak found and fixed: `scene/sound_cues_test` went red in its pack from a page name timer (2.6 s, `scripts/fx/page_flight.gd`) left by `match_rules_test`'s page test, which freed its world too early. That test now keeps its world until the game's own name timers have run out. The fix is in the test.
- Step 3: done. `tests/scene/special_worlds_test.gd` (and `.uid`) deleted. Its three worlds run in the soak.
- Step 4 (spells): done. `tests/spells/every_spell_test.gd` casts all 75 spells once each (75 `PROGRESS casting` lines, none skipped). Its six rules are the old files' rules. Check 4.1 (old and new together, before any deletion): all 22 spell jobs green. Coverage of the old files, for the record: the cast file cast all 75; the effects files judged all 75 for "does something" and states; the cleanup files judged 65 and skipped 10 (Golem, Supernova, Bathe, Frost Bridge, Geyser, Tide Surf, Water Jet, Featherfall, Tornado, Lily Pads: over the 600-frame cap of the school files, and not in the long file's list). The new file judges all 75, so its cleanup bar is stricter. The 16 old files (and the orphan `spell_cleanup_test.gd.uid`) are deleted. `PACKS["spells"]` is 2. Time: alone 55 to 65 s on one run, so the file is split by school as the chapter says: `spells/every_spell_test[Fire,Water,Air]` 38 to 41 s, `[Earth,Flora,Shadow,Blood]` 36 to 40 s (42 + 33 = 75 spells).
  - The cleanup check's one rule change (decided by the advisor, 2026-12-07): a rival's own body flames are not counted for a spell whose old cleanup file had no rival (every spell except Faint and Leech). Reason and probe in 31b. The bar is otherwise the same.
- Step 5 (one world per file): `match_rules_test` (one world in `before()`, win test last, waits for `won` with a cap of 300 frames instead of a fixed 300; alone 24 to 28 s before, 14 s after). `screens_load_test` (one world in `before()`; alone 25 s before, 19 s after). `wizard_death_test` (one world in `before()`, person found first, two rival subjects, the others' brains off; the test waits until the dead body is still, cap 600 frames, then measures the tape with the bar unchanged; alone about 11 to 13 s).
  - Found on the way: `is_person()` is `brain == null and is_multiplayer_authority()` (`scripts/wizard/wizard.gd:1785`). Turning brains off makes every wizard the "person", so the person must be found before the brains go off. Done in all three files; any other file that does the same needs it.
  - The page test for `match_rules_test` was added in an earlier session (it is the test the chapter asked for); it uses the shared world.
- Step 6: done. `controls_test` moved to `tests/unit/` (plain `mv`), header `Layer: unit`. `python tools/test.py controls`: green.
- Step 7 (final state, measured 2026-12-07 on this machine):
  - `--full` seed 1: 124 s, 8 of 56 red. Seed 2: 119 s, 9 of 56 (the 8, plus soak `portals`, a known Rival3 case). Seed 3: 119 s, 9 of 56 (the 8, plus soak `mountains`, known).
  - Everyday run (seed 1): 75 s, 8 of 50 red (the 8 known).
  - `--alone` (everyday set, seed 1): 130 s, 8 of 50 red. Same verdicts as the packed everyday run: yes.
  - `--workers 4`: 91 s. `--workers 6`: 79 s. Default 5 unchanged.
  - `wizard_death_test` alone on seeds 1 to 10: green on all ten. The scene layer packed and alone on seeds 1, 2 and 3: all green, same verdicts both ways.
  - The 8 known reds, unchanged from before this job: static `american_spelling`, `credits_audit`, `resources_exist`, `sounds_audit`; lint `gdlint` (41 problems); audit `spell_facts_test`, `spell_sounds_test`, `states_test`. Soak Rival3 on seeds 2 and 3 (brain, not ours).
- For the owner's helper (not me): `CLAUDE.md` and `07_testing.md` should say to run `python tools/test.py --full` before a commit and at the end of a big job, and `python tools/test.py` otherwise.
- Found, not changed (owner's, in committed game code): `scripts/arena/lab.gd` has a `print("DBG entered by ...")` line in HEAD. It is outside this job.
- What no test can see: how sounds sound, how the controls feel (unchanged from chapter 31).
