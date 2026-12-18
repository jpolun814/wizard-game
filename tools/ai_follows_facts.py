"""Changes a fact about a spell and shows whether what an AI wizard casts follows it. Which figures are changed is drawn from the seed, so no one picks them
to suit the AI. Nothing on disk is changed.

    python tools/ai_follows_facts.py [SEED]        (no seed: one is drawn and printed; set GODOT to the engine if it is not found)

1. A light that burns out sooner (the cap in the world and the figure the AI reads, both): it should be cast again more often, about as often as it goes out.
2. One of two attacks made much dearer: its share of the casts should fall. (A share, since a dear spell is cast less often for want of stamina alone.)"""
import json, os, random, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GODOT = os.environ.get("GODOT") or os.path.expanduser(r"~\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64_console.exe")
DICE = (0, 1, 2)  # each case is played this many ways, and the casts added up
LIGHT_SECONDS = 120
FIGHT_SECONDS = 60


def play(dice, **asked):
    words = ["%s=%s" % (k, str(v).replace(" ", "%")) for k, v in asked.items()] + ["dice=%d" % dice]
    done = subprocess.run([GODOT, "--headless", "--fixed-fps", "60", "--path", ROOT, "ai_tools/arena/facts_probe.tscn", "--"] + words,
                          capture_output=True, text=True, timeout=240)
    for line in done.stdout.splitlines():
        if line.startswith("PROBE "):
            if "SCRIPT ERROR" in done.stdout + done.stderr:
                break
            return json.loads(line[6:])
    sys.exit("the probe did not run:\n" + (done.stdout + done.stderr)[-2000:])


def total(**asked):
    cast = {}
    for dice in DICE:
        for name, n in play(dice, **asked)["cast"].items():
            cast[name] = cast.get(name, 0) + n
    return cast


def main():
    seed = int(sys.argv[1]) if len(sys.argv) > 1 else random.randrange(10000)
    draw = random.Random(seed)
    print("seed %d" % seed)
    failed = 0

    shorter = draw.randint(5, 15)
    light = dict(book="Glowcap", dark=1, gap=1200, seconds=LIGHT_SECONDS)
    before = total(**light).get("Glowcap", 0)
    after = total(lasts="Glowcap:%d" % shorter, **light).get("Glowcap", 0)
    due = [len(DICE) * LIGHT_SECONDS / 60, len(DICE) * LIGHT_SECONDS / shorter]
    good = after > before and due[1] * 0.5 <= after <= due[1] * 2.0 and before <= due[0] * 2.0
    failed += not good
    print("%s Glowcap's light cut from 60 s to %d s: cast %d times before, %d after, in %d x %d s (once each time it goes out would be %d and %d)"
          % ("PASS" if good else "FAIL", shorter, before, after, len(DICE), LIGHT_SECONDS, round(due[0]), round(due[1])))

    dear = draw.choice(["Ignite", "Frostbolt"])
    factor = draw.choice([3, 4, 5])
    cost = {"Ignite": 15, "Frostbolt": 15}
    with open(os.path.join(ROOT, "data", "spells", dear.lower() + ".tres"), encoding="utf-8") as f:
        for line in f:
            if line.startswith("cost = "):
                cost[dear] = float(line.split("=")[1])
    fight = dict(book="Ignite,Frostbolt", gap=220, seconds=FIGHT_SECONDS)
    shares = []
    for extra in ({}, {"cost": "%s:%d" % (dear, cost[dear] * factor)}):
        cast = total(**fight, **extra)
        shares.append((cast.get(dear, 0), sum(cast.values())))
    share = [n / max(1, of) for n, of in shares]
    good = shares[0][0] > 0 and share[1] < share[0] * 0.75
    failed += not good
    print("%s %s made %d times dearer: %d of %d casts before (%d%%), %d of %d after (%d%%)"
          % ("PASS" if good else "FAIL", dear, factor, shares[0][0], shares[0][1], round(100 * share[0]), shares[1][0], shares[1][1], round(100 * share[1])))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
