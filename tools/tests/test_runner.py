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
        yield "scene", lambda: runner.run_gut("gut", "scene", "godot", "res://x", self.folder, self.folder, [])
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


if __name__ == "__main__":
    unittest.main()
