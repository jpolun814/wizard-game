"""Writes perf_report.html: one self-contained page (inline SVG, no outside libraries) from the performance logs (see read_perf.py).

For each world it draws: (1) the frame time over the world, the average and the worst frame of each 0.1 s with the hitches marked; (2) for
the worst hitches, a stacked bar of which parts of the game cost what, and the time the parts do not account for; (3) the lag marks and the
casts, portals, falls and pages from the match log on one timeline; and, across all the matches in the folder, (4) a table by biome.
Colors follow the dataviz reference palette in fixed slot order, the parts that cost most first; a hitch is marked by a shape and a word as well as its color.

Usage:
    uv run --isolated --with zstandard python -I tools/perf_chart.py [FILE_OR_FOLDER] [--out PATH] [--worst N]
    With no folder it reads the game's perf_logs folder. Without --out it writes perf_report.html in the system temp folder.
"""
import argparse
import html
import os
import sys
import tempfile

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import read_perf  # noqa: E402

OWN_PARTS = 6          # the timed parts drawn each in its own color (the categorical slots); the rest are drawn together
OTHER = "other timed parts"
EVENT_ROWS = [("cast", "Cast", 1), ("portal", "Portal", 3), ("fall", "Fall", 0), ("page", "Page", 4)]  # kind, label, slot (0: critical)
WIDTH = 960
PLOT_LEFT = 64
PLOT_RIGHT = 24
HITCH_MS = 25.0
FPS60_MS = 1000.0 / 60.0

CSS = """
:root { color-scheme: light; --surface-1: #ffffff; --text-primary: #191919; --text-secondary: #666666; --grid: #e4e4e4;
  --series-1: #257de0; --series-2: #f47230; --series-3: #00b894; --series-4: #f2a600; --series-5: #ee7fac; --series-6: #008a17;
  --critical: #dc3c3d; --neutral: #9c9c9c; --other: #5f5f5f; }
@media (prefers-color-scheme: dark) {
  :root { color-scheme: dark; --surface-1: #191919; --text-primary: #efefef; --text-secondary: #9c9c9c; --grid: #333333;
    --series-1: #338ced; --series-2: #e76624; --series-3: #00a888; --series-4: #d28e05; --series-5: #e24d8b; --series-6: #0aac23;
    --critical: #eb6263; --neutral: #6b6b6b; --other: #b8b8b8; }
}
body { background: var(--surface-1); color: var(--text-primary); font: 14px/1.4 system-ui, sans-serif; margin: 24px auto; max-width: 1020px; }
h1 { font-size: 20px; margin: 0 0 4px; } h2 { font-size: 16px; margin: 28px 0 6px; } p.note { color: var(--text-secondary); margin: 2px 0 10px; }
svg { display: block; width: 100%; height: auto; }
svg text { fill: var(--text-secondary); font-size: 11px; }
.legend { display: flex; flex-wrap: wrap; gap: 4px 16px; color: var(--text-primary); margin: 6px 0 12px; font-size: 12px; }
.legend span::before { content: ""; display: inline-block; width: 10px; height: 10px; margin-right: 5px; vertical-align: -1px; background: var(--c); }
table { border-collapse: collapse; font-size: 13px; } th, td { text-align: right; padding: 4px 12px; border-bottom: 1px solid var(--grid); }
th:first-child, td:first-child { text-align: left; }
"""


def esc(value):
    return html.escape(str(value))


def scale(value, lo, hi, a, b):
    if hi == lo:
        return a
    return a + (value - lo) * (b - a) / (hi - lo)


def y_ticks(top):
    """Gridlines and labels at a round step, about eight of them up to the top."""
    step = 10
    while top / step > 8:  # 10, 20, 50, 100, 200, 500 ...: a stall of seconds is in the logs too
        step = step * 5 // 2 if str(step).startswith("2") else step * 2
    return [v for v in range(0, int(top) + 1, step)]


def own_parts(worlds):
    """The parts drawn in their own color, as name -> color: those of the logs that cost the most over all their worlds' hitches, so a part keeps its
    color through the whole page."""
    total = {}
    for world in worlds:
        for hitch in world["hitches"]:
            for name, ms in hitch.get("parts", {}).items():
                total[name] = total.get(name, 0.0) + float(ms)
    dearest = sorted(total, key=lambda name: (-total[name], name))[:OWN_PARTS]
    return {name: "var(--series-%d)" % (1 + k) for k, name in enumerate(dearest)}


def segments(parts, own):
    """One hitch's bar from the bottom up, as (name, ms, color): the parts with a color of their own, then all the others together."""
    out = [(name, float(parts[name]), color) for name, color in own.items() if float(parts.get(name, 0.0)) > 0.0]
    other = sum(float(ms) for name, ms in parts.items() if name not in own)
    if other > 0.0:
        out.append((OTHER, other, "var(--other)"))
    return out


def frame_svg(world):
    """Chart 1: the average and worst frame of each 0.1 s, the hitches, the 60 fps line, the hitch line, on one axis in ms."""
    windows = world["windows"]
    height, top_pad, bottom_pad = 300, 16, 36
    span = max([float(w["t"]) for w in windows] + [float(h["t"]) for h in world["hitches"]] + [1.0])
    top = max([40.0] + [float(w["gap_max"]) for w in windows])
    top = 10.0 * (int(top // 10) + 1)
    out = [f'<svg viewBox="0 0 {WIDTH} {height}" role="img" aria-label="Frame time over the world">']
    for v in y_ticks(top):
        y = scale(v, 0, top, height - bottom_pad, top_pad)
        out.append(f'<line x1="{PLOT_LEFT}" x2="{WIDTH - PLOT_RIGHT}" y1="{y:.1f}" y2="{y:.1f}" style="stroke:var(--grid)" stroke-width="1"/>')
        out.append(f'<text x="{PLOT_LEFT - 8}" y="{y + 4:.1f}" text-anchor="end">{v} ms</text>')
    for label, value, color in (("60 fps", FPS60_MS, "var(--text-secondary)"), ("hitch", HITCH_MS, "var(--critical)")):
        y = scale(value, 0, top, height - bottom_pad, top_pad)
        out.append(f'<line x1="{PLOT_LEFT}" x2="{WIDTH - PLOT_RIGHT}" y1="{y:.1f}" y2="{y:.1f}" style="stroke:{color}" stroke-width="1"/>')
        below = 12 if label == "60 fps" else -4  # the 60 fps line sits in the data, so its name goes under it
        out.append(f'<text x="{PLOT_LEFT + 6}" y="{y + below:.1f}" text-anchor="start" style="fill:{color}">{label} {value:.1f} ms</text>')

    def xy(t, ms):
        return scale(t, 0, span, PLOT_LEFT, WIDTH - PLOT_RIGHT), scale(ms, 0, top, height - bottom_pad, top_pad)
    for series, field, slot in (("worst frame", "gap_max", 2), ("average frame", "gap_mean", 1)):
        points = " ".join("%.1f,%.1f" % xy(float(w["t"]), float(w[field])) for w in windows)
        if points:
            out.append(f'<polyline points="{points}" fill="none" style="stroke:var(--series-{slot})" stroke-width="1.5">'
                       f'<title>{series} per 0.1 s</title></polyline>')
    gaps = sorted((float(h["gap_ms"]) for h in world["hitches"]), reverse=True)
    worst_cut = gaps[4] if len(gaps) > 5 else 0.0
    for hitch in world["hitches"]:
        x, y = xy(float(hitch["t"]), float(hitch["gap_ms"]))
        part, ms = read_perf.costliest(hitch.get("parts", {}))
        out.append(f'<circle cx="{x:.1f}" cy="{y:.1f}" r="4" style="fill:var(--critical)"><title>hitch at {float(hitch["t"]):.2f} s: '
                   f'{float(hitch["gap_ms"]):.1f} ms, {esc(part)} {ms:.1f} ms</title></circle>')
        if float(hitch["gap_ms"]) >= worst_cut:  # a number only on the five worst: every point labelled is unread
            out.append(f'<text x="{x:.1f}" y="{y - 7:.1f}" text-anchor="middle" style="fill:var(--critical)">! {float(hitch["gap_ms"]):.0f}</text>')
    for mark in world["marks"]:
        x, _ = xy(float(mark["t"]), 0)
        out.append(f'<line x1="{x:.1f}" x2="{x:.1f}" y1="{top_pad}" y2="{height - bottom_pad}" style="stroke:var(--text-primary)" stroke-width="1">'
                   f'<title>lag marked at {float(mark["t"]):.2f} s</title></line>')
    for k in range(0, int(span) + 1, max(1, int(span // 8))):
        x, _ = xy(float(k), 0)
        out.append(f'<text x="{x:.1f}" y="{height - bottom_pad + 16}" text-anchor="middle">{k} s</text>')
    out.append("</svg>")
    return "".join(out)


def hitch_svg(world, count, own):
    """Chart 2: for the worst hitches, one stacked bar of what cost what, the rest in neutral gray."""
    hitches = sorted(world["hitches"], key=lambda r: -float(r["gap_ms"]))[:count]
    hitches.sort(key=lambda r: float(r["t"]))
    if not hitches:
        return "<p class='note'>No frame in this world went over 25 ms.</p>"
    height, top_pad, bottom_pad = 260, 16, 56
    top = 10.0 * (int(max(float(h["gap_ms"]) for h in hitches) // 10) + 1)
    slot_w = (WIDTH - PLOT_LEFT - PLOT_RIGHT) / len(hitches)
    bar_w = min(42.0, slot_w * 0.6)
    out = [f'<svg viewBox="0 0 {WIDTH} {height}" role="img" aria-label="Which parts cost what in the worst hitches">']
    for v in y_ticks(top):
        y = scale(v, 0, top, height - bottom_pad, top_pad)
        out.append(f'<line x1="{PLOT_LEFT}" x2="{WIDTH - PLOT_RIGHT}" y1="{y:.1f}" y2="{y:.1f}" style="stroke:var(--grid)" stroke-width="1"/>')
        out.append(f'<text x="{PLOT_LEFT - 8}" y="{y + 4:.1f}" text-anchor="end">{v} ms</text>')
    for i, hitch in enumerate(hitches):
        cx = PLOT_LEFT + slot_w * (i + 0.5)
        x = cx - bar_w / 2
        base = height - bottom_pad
        spent = 0.0
        parts = hitch.get("parts", {})
        for name, ms, color in segments(parts, own):
            y_top = scale(spent + ms, 0, top, base, top_pad)
            y_bot = scale(spent, 0, top, base, top_pad)
            # a 2 px gap of the surface between the segments (the dataviz mark spec)
            out.append(f'<rect x="{x:.1f}" y="{y_top + 1:.1f}" width="{bar_w:.1f}" height="{max(y_bot - y_top - 2, 1):.1f}" '
                       f'style="fill:{color}"><title>{esc(name)} {ms:.1f} ms</title></rect>')
            spent += ms
        rest = max(float(hitch["gap_ms"]) - spent, 0.0)
        if rest > 0.0:
            y_top = scale(spent + rest, 0, top, base, top_pad)
            y_bot = scale(spent, 0, top, base, top_pad)
            out.append(f'<rect x="{x:.1f}" y="{y_top + 1:.1f}" width="{bar_w:.1f}" height="{max(y_bot - y_top - 2, 1):.1f}" '
                       f'style="fill:var(--neutral)"><title>not in a timed part {rest:.1f} ms</title></rect>')
        out.append(f'<text x="{cx:.1f}" y="{top_pad + 2:.1f}" text-anchor="middle" style="fill:var(--critical)">'
                   f'{float(hitch["gap_ms"]):.0f} ms</text>')
        out.append(f'<text x="{cx:.1f}" y="{height - bottom_pad + 16}" text-anchor="middle">{float(hitch["t"]):.1f} s</text>')
    out.append("</svg>")
    legend = "".join(f'<span style="--c:{color}">{esc(name)}</span>' for name, color in own.items())
    legend += f'<span style="--c:var(--other)">{OTHER}</span>'
    legend += '<span style="--c:var(--neutral)">not in a timed part</span>'
    return "".join(out) + f'<div class="legend">{legend}</div>'


def timeline_svg(world):
    """Chart 3: the lag marks and the casts, portals, falls and pages of the match log, on the same seconds as chart 1."""
    records = world["match"]
    span = max([float(w["t"]) for w in world["windows"]] + [1.0])
    row_h, top_pad = 22, 14
    height = top_pad + row_h * len(EVENT_ROWS) + 26
    out = [f'<svg viewBox="0 0 {WIDTH} {height}" role="img" aria-label="Lag marks and match events on one timeline">']
    for row, (kind, label, slot) in enumerate(EVENT_ROWS):
        y = top_pad + row * row_h
        out.append(f'<text x="{PLOT_LEFT - 8}" y="{y + 12}" text-anchor="end">{label}</text>')
        color = "var(--critical)" if slot == 0 else f"var(--series-{slot})"
        for r in records:
            if r.get("type") == kind:
                x = scale(float(r["t"]), 0, span, PLOT_LEFT, WIDTH - PLOT_RIGHT)
                out.append(f'<rect x="{x:.1f}" y="{y + 2}" width="2" height="{row_h - 6}" style="fill:{color}">'
                           f'<title>{label} at {float(r["t"]):.2f} s</title></rect>')
    for mark in world["marks"]:
        x = scale(float(mark["t"]), 0, span, PLOT_LEFT, WIDTH - PLOT_RIGHT)
        out.append(f'<line x1="{x:.1f}" x2="{x:.1f}" y1="{top_pad - 4}" y2="{top_pad + row_h * len(EVENT_ROWS)}" style="stroke:var(--text-primary)">'
                   f'<title>lag marked at {float(mark["t"]):.2f} s</title></line>')
    out.append("</svg>")
    legend = "".join(f'<span style="--c:{"var(--critical)" if s == 0 else f"var(--series-{s})"}">{esc(label)}</span>' for _, label, s in EVENT_ROWS)
    return "".join(out) + f'<div class="legend">{legend}<span style="--c:var(--text-primary)">lag mark</span></div>'


def world_section(world, count, own):
    name = os.path.basename(world["path"])
    frames = world["frames"]
    fps = frames / world["seconds"] if world["seconds"] > 0 else 0.0
    share25 = 100.0 * world["over"]["over_25"] / frames if frames else 0.0
    head = (f"<h2>{esc(name)}: {esc(world['biome'])}</h2>"
            f"<p class='note'>{world['seconds']:.1f} s, {frames} frames, average {fps:.1f} fps, worst frame {world['worst']:.1f} ms, "
            f"{share25:.2f}% of frames over 25 ms, {len(world['hitches'])} hitches, {len(world['marks'])} lag marks.</p>")
    legend = '<div class="legend"><span style="--c:var(--series-1)">average frame</span>' \
             '<span style="--c:var(--series-2)">worst frame in 0.1 s</span><span style="--c:var(--critical)">hitch (over 25 ms)</span></div>'
    return (head + "<h3 style='font-size:13px;margin:8px 0 2px'>Frame time</h3>" + frame_svg(world) + legend +
            "<h3 style='font-size:13px;margin:12px 0 2px'>What cost most in the worst hitches</h3>" + hitch_svg(world, count, own) +
            "<h3 style='font-size:13px;margin:12px 0 2px'>Lag marks and the match</h3>" + timeline_svg(world))


def biome_table(worlds):
    by = {}
    for w in worlds:
        if w["frames"] == 0:
            continue
        entry = by.setdefault(w["biome"], {"worlds": 0, "frames": 0, "seconds": 0.0, "worst": 0.0, "over25": 0})
        entry["worlds"] += 1
        entry["frames"] += w["frames"]
        entry["seconds"] += w["seconds"]
        entry["worst"] = max(entry["worst"], w["worst"])
        entry["over25"] += w["over"]["over_25"]
    rows = []
    for biome in sorted(by):
        e = by[biome]
        fps = e["frames"] / e["seconds"] if e["seconds"] else 0.0
        rows.append(f"<tr><td>{esc(biome)}</td><td>{e['worlds']}</td><td>{fps:.1f}</td><td>{e['worst']:.1f}</td>"
                    f"<td>{100.0 * e['over25'] / e['frames']:.2f}%</td></tr>")
    if not rows:
        return "<p class='note'>No frames recorded.</p>"
    return ("<table><tr><th>biome</th><th>worlds</th><th>average fps</th><th>worst frame (ms)</th><th>frames over 25 ms</th></tr>"
            + "".join(rows) + "</table>")


def build(target, count):
    paths = read_perf.perf_logs(target)
    worlds = []
    for path in paths:
        perf, match = read_perf.load(path)
        worlds.append(read_perf.world_of(perf, match, path))
    own = own_parts(worlds)
    body = "".join(world_section(w, count, own) for w in worlds if w["frames"] > 0)
    if not body:
        body = "<p class='note'>No performance logs with frames in %s.</p>" % esc(target)
    return ("<!DOCTYPE html><html lang='en'><head><meta charset='utf-8'><title>Performance report</title>"
            f"<style>{CSS}</style></head><body><h1>Performance report</h1>"
            "<p class='note'>Frame times from the game's performance logs. Hover a mark for its value. Hitches are red and marked with a !.</p>"
            + body +
            "<h2>All matches by biome</h2>" + biome_table(worlds) + "</body></html>")


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("target", nargs="?", default=read_perf.game_folder(), help="a perf log or a folder of them")
    parser.add_argument("--out", default=os.path.join(tempfile.gettempdir(), "perf_report.html"), help="where to write the page")
    parser.add_argument("--worst", type=int, default=10, help="how many hitches the bars show per world")
    args = parser.parse_args()
    page = build(args.target, args.worst)
    with open(args.out, "w", encoding="utf-8") as f:
        f.write(page)
    print("wrote %s" % args.out)


if __name__ == "__main__":
    main()
