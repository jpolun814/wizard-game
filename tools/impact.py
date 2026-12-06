"""Which checks a change can affect (test impact analysis: https://martinfowler.com/articles/rise-test-impact-analysis.html).

    python tools/impact.py                  the checks the files git says are changed can affect, and why
    python tools/impact.py FILE FILE ...    the same for these files

A check can be affected by a file when the file is in what the check reaches: its own scene and script, then every script, scene, resource, picture, sound and data file
they name, then everything those name, and so on. A file is named by
  * a class name used in a script (the class_name of another script),
  * an autoload's name (project.godot),
  * a "res://" path written in a script, scene or resource; a path that is a folder, or the start of a path made at run time ("res://data/spells/" + name, "res://x/%s.gd"),
    names every file under that folder.
Godot's own `--verbose` log lists the resources a run loads, but not the scripts (they come through the script cache), so this reads the files instead. It reads more than a run
loads and never less of what is written down: it can select a check that does not need to run, never skip one that does. What it cannot know, it answers by choosing every check:
  * project.godot, a file deleted or moved (what named it is no longer in the tree), and the tools that run the checks (run_checks.py, steady.py, impact.py, batch_run, check_end);
  * a file whose kind it does not read (a name made at run time that is not written anywhere as a path, and a file read by a program outside the project).
A changed file that no check reaches (a note in docs/, a tool, a picture nothing names) selects none, and is listed so that it can be seen.
"""
import glob
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))

LEFT_OUT = {".git", ".godot", "docs", "reports", "art_source", "build", "__pycache__", ".claude", "android", "addons", ".github", "tools"}
READ = (".gd", ".tscn", ".tres", ".gdshader", ".json", ".cfg", ".godot", ".res")   # the kinds of file whose text can name other files
EVERYTHING = ("project.godot", "tools/run_checks.py", "tools/steady.py", "tools/impact.py", "tests/tools/batch_run.gd", "tests/tools/batch_run.tscn", "tests/support/check_end.gd")
CLASS = re.compile(r"^class_name\s+(\w+)", re.M)
WORD = re.compile(r"\b[A-Z]\w*\b")
COMPARES = ("begins_with(", "ends_with(", " == ", " != ", ".contains(", ".find(")   # a line that only asks about a path loads nothing
PATH = re.compile(r"res://[^\"'\s)]*")


def project_files():
    """Every file of the project that a check can reach, as paths with forward slashes from the project's root."""
    found = []
    for folder, names, files in os.walk(ROOT):
        rel = os.path.relpath(folder, ROOT)
        if rel == ".":
            names[:] = [n for n in names if n not in LEFT_OUT]
        for name in files:
            found.append(name if rel == "." else (rel + "/" + name).replace("\\", "/"))
    return found


def code_of(path):
    """The text of a file that can name other files, without the lines that are only a comment."""
    try:
        with open(os.path.join(ROOT, path), encoding="utf-8", errors="replace") as text:
            lines = text.read().splitlines()
    except OSError:
        return ""
    if path.endswith(".gd"):
        lines = [l for l in lines if not l.lstrip().startswith("#")]
    return "\n".join(lines)


class Graph:
    """What names what, over the whole project."""

    def __init__(self):
        self.files = project_files()
        self.have = set(self.files)
        self.classes = {}
        self.autoloads = {}
        self.main_scene = ""
        for path in self.files:
            if path.endswith(".gd"):
                m = CLASS.search(code_of(path))
                if m:
                    self.classes[m.group(1)] = path
        project = code_of("project.godot")
        for m in re.finditer(r'^(\w+)="\*?(res://[^"]+)"', project, re.M):
            if m.group(2).endswith(".gd"):
                self.autoloads[m.group(1)] = m.group(2)[6:]
        m = re.search(r'^run/main_scene="res://([^"]+)"', project, re.M)
        self.main_scene = m.group(1) if m else ""
        self.edges = {}
        for path in self.files:
            if path.endswith(READ):
                self.edges[path] = self._names_in(path)

    def _under(self, folder):
        folder = folder.rstrip("/") + "/"
        return [p for p in self.files if p.startswith(folder)]

    def _names_in(self, path):
        text = code_of(path)
        named = set()
        if path.endswith(".gd"):
            for word in set(WORD.findall(text)):
                if word in self.classes:
                    named.add(self.classes[word])
                elif word in self.autoloads:
                    named.add(self.autoloads[word])
        for line in text.splitlines():
            if "res://" in line and not any(n in line for n in COMPARES):
                named.update(self._paths_in(line))
        named.discard(path)
        return named

    def _paths_in(self, line):
        named = set()
        for found in PATH.findall(line):
            found = found[6:]
            for cut in ("%", "{", "\\"):  # (a path that is finished at run time: what comes before is the folder)
                found = found.split(cut)[0]
            if found in self.have:
                named.add(found)
            elif found.endswith("/") or found == "" or os.path.isdir(os.path.join(ROOT, found)):
                named.update(self._under(found))
            else:
                stem = found.rsplit("/", 1)[0] if "/" in found else ""
                named.update(self._under(stem) if stem else self.files)  # (a name that begins a path: every file where it is)
        return named

    def reach(self, roots):
        """Every file the roots name, and what those name, and so on."""
        seen = set()
        todo = [r for r in roots if r in self.have]
        while todo:
            path = todo.pop()
            if path in seen:
                continue
            seen.add(path)
            todo.extend(self.edges.get(path, ()))
        return seen


def checks_to_run(full):
    """The checks (name, kind, args) that tools/run_checks.py runs, with the quick set and the slow."""
    import run_checks
    return run_checks.CHECKS + (run_checks.SLOW if full else [])


def roots_of(graph, check):
    import run_checks
    name, kind, _ = check
    base = name.split("#")[0].split(":")[0]
    roots = set(graph.autoloads.values())
    for extension in ("gd", "tscn"):
        roots.add(run_checks.test_file(base, extension))
    if kind == "net":
        roots.add(graph.main_scene)
    if kind == "script":
        roots -= set(graph.autoloads.values())   # (run with -s: none of the game's autoloads)
    return roots


def changed_files():
    """The files git says differ from the last commit (modified, added, untracked), and the ones it says are gone."""
    out = subprocess.run(["git", "status", "--porcelain", "-z", "--untracked-files=all"], stdout=subprocess.PIPE, cwd=ROOT).stdout.decode("utf-8", "replace")
    changed, gone = [], []
    fields = out.split("\0")
    k = 0
    while k < len(fields):
        entry = fields[k]
        k += 1
        if len(entry) < 4:
            continue
        status, path = entry[:2], entry[3:]
        if "R" in status or "C" in status:
            gone.append(fields[k])  # (the old name comes next)
            k += 1
        if "D" in status:
            gone.append(path)
        else:
            changed.append(path)
    return changed, gone


def affected(changed, gone, full=True):
    """(the names of the checks a change can affect, or None for every check; why each; the changed files no check reaches)."""
    graph = Graph()
    everything = [p for p in changed + gone if p in EVERYTHING]
    if everything:
        return None, {"all": "%s changed" % everything[0]}, []
    if gone:
        return None, {"all": "%s was removed or moved" % gone[0]}, []
    sources = set()
    for path in changed:
        if path.endswith(".import"):
            path = path[:-7]
        sources.add(path)
    picked, why, reached = set(), {}, set()
    for check in checks_to_run(full):
        reach = graph.reach(roots_of(graph, check))
        hit = sorted(sources & reach)
        reached |= set(hit)
        if hit:
            picked.add(check[0].split("#")[0])
            why.setdefault(check[0].split("#")[0], hit[0])
    ignored = sorted(p for p in sources if p not in reached and not p.startswith(("docs/", "tools/", "reports/", "art_source/")))
    return picked, why, ignored


def main():
    explicit = [a.replace("\\", "/") for a in sys.argv[1:]]
    changed, gone = (explicit, []) if explicit else changed_files()
    picked, why, ignored = affected(changed, gone)
    if picked is None:
        print("every check: %s" % why["all"])
        return 0
    print("%d changed files -> %d checks: %s" % (len(changed), len(picked), ", ".join(sorted(picked))))
    for name in sorted(picked):
        print("  %-28s because of %s" % (name, why[name]))
    if ignored:
        print("changed, and no check reaches them: %s" % ", ".join(ignored))
    return 0


if __name__ == "__main__":
    sys.exit(main())
