"""Plays AI arenas (ai_tools/arena/ai_arena.tscn), many at once, for the tools that add up who wins."""
import concurrent.futures
import json
import os
import subprocess

from godot_path import find_godot

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def play(args, path):
    """One arena with these arguments, which writes its result to `path`. Returns the result, or None if it wrote none."""
    subprocess.run([find_godot(), "--headless", "--fixed-fps", "60", "--path", ROOT, "ai_tools/arena/ai_arena.tscn", "--"] + args + ["result=" + path],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=900)
    return result(path)


def result(path):
    if not os.path.exists(path):
        return None
    with open(path) as f:
        return json.loads(f.readline())


def pool():
    """As many at once as there are cores, less one."""
    return concurrent.futures.ThreadPoolExecutor(max_workers=max(1, (os.cpu_count() or 4) - 1))
