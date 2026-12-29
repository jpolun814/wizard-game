"""A job of tools/test.py that runs out of time is a failed layer with its output, whether the program's output comes as text or as bytes (#395)."""
import importlib.util
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import logs

spec = importlib.util.spec_from_file_location("run_tests", os.path.join(logs.TOOLS, "test.py"))
runner = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = runner  # (its dataclass looks itself up)
spec.loader.exec_module(runner)


class OutOfTime(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)

    def late(self, *streams):
        def run(cmd, **kwargs):
            raise subprocess.TimeoutExpired(cmd, kwargs["timeout"], output=streams[0], stderr=streams[1])
        return mock.patch.object(runner.subprocess, "run", run)

    def check(self, result, layer):
        self.assertEqual((result.passed, result.layer), (False, layer))
        text = result.log_path.read_text(encoding="utf-8")
        self.assertIn("written out", text)
        self.assertIn("written aside", text)
        return result.summary

    def jobs(self):
        yield "scene", lambda: runner.run_gut("gut", "scene", "godot", ["x"], self.folder, self.folder, [])
        yield "soak", lambda: runner.run_soak("soak", "godot", ["castle"], 1, False, self.folder, self.folder, [])

    def test_with_bytes_and_with_text(self):
        for streams in ((b"written out\n", b"written aside\n"), ("written out\n", "written aside\n")):
            with self.late(*streams):
                for layer, job in self.jobs():
                    self.assertIn("timeout after 180s", self.check(job(), layer))

    def test_the_network_check_says_how_long_it_waited(self):
        for streams in ((b"written out\n", b"written aside\n"), ("written out\n", None)):
            server = mock.Mock(**{"poll.return_value": 0})
            with self.late(*streams), mock.patch.object(runner.subprocess, "Popen", return_value=server), \
                    mock.patch.object(runner, "_wait_for_server_ready", return_value=True):
                result = runner.run_net("godot", self.folder, self.folder, [])
            self.assertEqual(result.summary, "client timeout (%ds)" % runner.NET_CLIENT_TIMEOUT)
            self.assertIn("written out", result.log_path.read_text(encoding="utf-8"))


class DealtOut(unittest.TestCase):
    def test_every_test_file_is_run_by_one_job(self):
        """A file left out would never fail, and nothing would say so (#456)."""
        run = []
        with mock.patch.object(runner, "run_gut", lambda *args: run.extend(args[3])):
            for _name, layer, job in runner.build_jobs("godot", Path(), Path(), [], 1):
                if layer in ("unit", "scene"):
                    job()
        there = [path.relative_to(runner.ROOT).as_posix() for path in (runner.ROOT / "tests").rglob("test_*.gd")
                 if path.parent.name != "support"]
        self.assertGreater(len(there), 100)
        self.assertEqual(sorted(run), sorted(there))


class RunFolder(unittest.TestCase):
    """What a run's programs write goes when the run ends, and its logs stay."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.logs = Path(folder.name) / "logs"
        self.used = None

    def play(self, job):
        def build(godot, run_dir, log_dir, ignores, seed):
            self.used = run_dir
            return [("one", "unit", lambda: job(run_dir, log_dir))]
        with mock.patch.object(runner, "build_jobs", build), \
                mock.patch.object(runner, "find_godot", return_value="godot"), \
                mock.patch.object(sys, "argv", ["test.py", "--log-dir", str(self.logs)]), \
                mock.patch("builtins.print"):
            return runner.main()

    def job(self, passed):
        def write(run_dir, log_dir):
            env = runner.isolated_env(run_dir, "one")
            (Path(env["APPDATA"]) / "played.txt").write_text("x", encoding="utf-8")
            log = log_dir / "one.log"
            log.write_text("what it said", encoding="utf-8")
            return runner.JobResult("one", "unit", passed, 0.0, "", log)
        return write

    def test_it_goes_whether_the_run_passes_or_fails(self):
        for passed in (True, False):
            self.assertEqual(self.play(self.job(passed)), 0 if passed else 1)
            self.assertFalse(self.used.exists())
            self.assertEqual((self.logs / "one.log").read_text(encoding="utf-8"), "what it said")

    def test_it_goes_when_a_job_breaks(self):
        def broken(run_dir, log_dir):
            raise RuntimeError("broken")
        with self.assertRaises(RuntimeError):
            self.play(broken)
        self.assertFalse(self.used.exists())


class CrashLogs(unittest.TestCase):
    """A crashed job's log is copied somewhere the next run will not clear (#423)."""

    def test_windows_heap_corruption_and_signal_exits_keep_log(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            log_path = root / "unit_audit.log"
            log_path.write_text("heap corrupted here", encoding="utf-8")
            crash_dir = root / "crashed"
            for code in (3221226356, -6):
                self.assertTrue(runner._is_crash_exit(code))
                saved = runner._keep_crash_log("unit_audit", code, log_path, crash_dir)
                self.assertIsNotNone(saved)
                self.assertEqual(saved.read_text(encoding="utf-8"), "heap corrupted here")
                self.assertIn(f"exit{code}", saved.name)
            self.assertFalse(runner._is_crash_exit(0))
            self.assertFalse(runner._is_crash_exit(1))


if __name__ == "__main__":
    unittest.main()
