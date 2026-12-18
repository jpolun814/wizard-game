"""How often a person holds a mouse button and keeps the cursor still on the screen, mid-stroke.

Reads the match logs (match_*.jsonl.zst) in the game's user folder. Records used:
  mouse   the cursor in the world, 20 times a second (x, y)
  person  the person's screen centre in the world (view_x, view_y), the same clock
  controls  the buttons held (buttons)
A "run" is a stretch of samples with a button down. A "still stretch" is a run of samples whose
screen-space position stays within R px of its first sample, for at least S seconds. A "mid-stroke"
still ends with movement before the buttons come up, so it is a pause inside a stroke, not the hand
lying still at release.

Run it (from the project folder):
  uv run --isolated --with zstandard python -I docs/handoff/32_measure/stroke_stillness.py

Caveats: runs include clicks and very short holds; "still" is a stand-in threshold, not a value the
owner has chosen; the logs are one owner's play, from before levels.
"""
import glob
import json
import os
import statistics

import zstandard

FOLDER = os.path.join(os.environ.get("APPDATA", ""), "Godot", "app_userdata", "wizard-game",
	"match_logs")
RADII = [3.0, 6.0, 12.0]  # px on the screen
STILLS = [0.25, 0.5, 0.8]  # seconds: 0.8 is one step time, the first ring under Q1


def records(path: str):
	with open(path, "rb") as fh:
		text = zstandard.ZstdDecompressor().stream_reader(fh).read().decode("utf-8", "replace")
	for line in text.splitlines():
		try:
			yield json.loads(line)
		except json.JSONDecodeError:
			continue


def samples(path: str) -> list:
	"""(t, screen_x, screen_y, buttons) at each mouse record."""
	view = None
	buttons = 0
	out = []
	for r in records(path):
		kind = r.get("type")
		if kind == "person" and "view_x" in r:
			view = (float(r["view_x"]), float(r["view_y"]))
		elif kind == "controls":
			buttons = int(r.get("buttons", 0))
		elif kind == "mouse" and view is not None:
			out.append((float(r["t"]), float(r["x"]) - view[0], float(r["y"]) - view[1], buttons))
	return out


def runs(seq: list):
	cur = []
	for s in seq:
		if s[3] != 0:
			cur.append(s)
		elif cur:
			yield cur
			cur = []
	if cur:
		yield cur


def still_stretches(run: list, radius: float, least: float) -> list:
	"""(first, last) index of each still stretch of at least `least` seconds."""
	out = []
	i = 0
	n = len(run)
	while i < n:
		j = i
		while (j + 1 < n and abs(run[j + 1][1] - run[i][1]) <= radius
				and abs(run[j + 1][2] - run[i][2]) <= radius):
			j += 1
		if j > i and run[j][0] - run[i][0] >= least:
			out.append((i, j))
			i = j + 1
		else:
			i += 1
	return out


def main() -> None:
	files = sorted(glob.glob(os.path.join(FOLDER, "match_*.jsonl.zst")))
	print("match logs read:", len(files))
	total = 0
	held = 0
	stats = {(rad, least): {"runs": 0, "durations": []} for rad in RADII for least in STILLS}
	for path in files:
		seq = samples(path)
		for run in runs(seq):
			total += 1
			if len(run) >= 10:  # at least 0.5 s of button held (20 samples a second)
				held += 1
			for rad in RADII:
				for least in STILLS:
					mids = [(a, b) for a, b in still_stretches(run, rad, least) if b < len(run) - 1]
					if mids:
						stats[(rad, least)]["runs"] += 1
					stats[(rad, least)]["durations"] += [run[b][0] - run[a][0] for a, b in mids]
	print("button-held runs:", total, " of which held 0.5 s or more:", held)
	print("")
	print("mid-stroke still stretches (the cursor is still, then moves again, before the release)")
	print("  radius  still for   runs with one   share of all runs   still stretches   median length")
	for rad in RADII:
		for least in STILLS:
			st = stats[(rad, least)]
			share = 100.0 * st["runs"] / total if total else 0.0
			med = statistics.median(st["durations"]) if st["durations"] else 0.0
			print("  %4.0f px  %5.2f s  %15d  %17.2f%%  %16d  %12.2f s" % (
				rad, least, st["runs"], share, len(st["durations"]), med))


if __name__ == "__main__":
	main()
