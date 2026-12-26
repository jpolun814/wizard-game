"""Where the Godot program is, for every tool that starts it."""
import os
import shutil
import sys
from pathlib import Path


def find_godot() -> str:
    """The GODOT environment variable; else the download in the home folder; else a `godot` on the PATH."""
    env_godot = os.environ.get("GODOT")
    if env_godot:
        return env_godot
    downloaded = Path.home() / "Downloads" / "Godot_v4.7.2-stable_win64.exe" / "Godot_v4.7.2-stable_win64_console.exe"
    if downloaded.exists():
        return str(downloaded)
    found = shutil.which("godot") or shutil.which("godot4")
    if found:
        return found
    sys.exit("Godot executable not found. Set GODOT environment variable.")
