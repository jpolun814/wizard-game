"""The measures of a person's play count the games played over the network with the others, and take only that machine's own person for the person
(#395)."""
import contextlib
import io
import os
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

import logs
import estimate_priors
import log_reader
import loop_measures
import measure_human
import measure_people
import perf_chart


class Games(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = folder.name
        self.match = logs.write(self.folder, "match_a_w1", logs.game(me=1, other=2, other_name="Rival2"))
        self.net = logs.write(self.folder, "net_b_w1", logs.game(me=3, other=4, other_name="Rival4"))

    def run_tool(self, tool, *args):
        done = subprocess.run([sys.executable, "-I", "-B", os.path.join(logs.TOOLS, tool), *args], capture_output=True, text=True, timeout=60)
        self.assertEqual(done.returncode, 0, done.stderr)
        return done.stdout

    def test_both_kinds_of_log_are_games(self):
        logs.write(self.folder, "perf_c", [])
        self.assertEqual(log_reader.games(self.folder), [self.match, self.net])

    def test_games_come_oldest_first_whatever_their_kind(self):
        older = logs.write(self.folder, "net_2026-01-01T00-00-00_w1", [])
        newer = logs.write(self.folder, "match_2026-02-01T00-00-00_w1", [])
        self.assertEqual([p for p in log_reader.games(self.folder) if "2026" in p], [older, newer])

    def test_a_game_in_both_folders_is_measured_once(self):
        for folder in ("match_logs", "received_logs"):
            os.mkdir(os.path.join(self.folder, folder))
        own = logs.write(os.path.join(self.folder, "match_logs"), "net_x_w1", logs.game(me=7, other=8, ticks=50))
        received = os.path.join(self.folder, "received_logs")
        logs.write(received, "peer7_net_x_w1", logs.game(me=7, other=8, ticks=50))
        another = logs.write(received, "peer8_net_x_w1", logs.game(me=8, other=7, ticks=50))
        self.assertEqual(measure_human.persons_logs(self.folder), [own, another])

    def test_this_person_is_the_one_the_person_records_are_of(self):
        self.assertEqual(log_reader.this_person(self.net), 3)
        kinds = {r["id"]: r["kind"] for r in log_reader.read(self.net) if r["type"] == "wizard"}
        self.assertEqual(kinds, {3: "person", 4: "brain"})

    def test_measure_human_counts_both(self):
        self.assertEqual(measure_human.measure([self.net])["strokes"]["Fireball"]["n"], 17)
        self.assertEqual(measure_human.measure(log_reader.games(self.folder))["strokes"]["Fireball"]["n"], 34)

    def test_measure_people_counts_both(self):
        self.assertIn("2 logs of real play read (of 2)", self.run_tool("measure_people.py", self.folder))

    def test_still_share_counts_both(self):
        out = self.run_tool("still_share.py", self.folder)
        self.assertRegex(out, r"castle\s+2\s+2 ")

    def test_loop_measures_counts_both(self):
        self.assertIn("Match files read: 2; kept as worlds: 2", self.run_tool("loop_measures.py", self.folder))
        self.assertEqual(loop_measures.measure(self.net)["pid"], 3)

    def test_another_persons_wizard_is_not_counted_as_this_person_or_an_ai(self):
        path = logs.write(self.folder, "net_d_w1", logs.game(me=5, other=6, other_name="Wizard6"))
        self.assertEqual({w["kind"] for i, w in measure_people.read(path)[0].items() if i == 6}, {"other"})
        self.assertEqual(loop_measures.measure(path)["pid"], 5)

    def test_estimate_priors_counts_both(self):
        out = os.path.join(self.folder, "priors.json")
        printed = io.StringIO()
        with mock.patch.object(estimate_priors, "OUT", out), mock.patch.object(sys, "argv", ["estimate_priors", self.folder]), \
                contextlib.redirect_stdout(printed):
            estimate_priors.main()
        self.assertTrue(os.path.exists(out))


class Chart(unittest.TestCase):
    def test_the_dearest_parts_have_colors_of_their_own_and_the_rest_are_together(self):
        parts = {"part%d" % k: float(k) for k in range(1, 11)}
        world = {"hitches": [{"parts": parts, "gap_ms": 80.0, "t": 1.0}]}
        own = perf_chart.own_parts([world])
        self.assertEqual(list(own), ["part10", "part9", "part8", "part7", "part6", "part5"])
        self.assertEqual(len(set(own.values())), 6)
        drawn = perf_chart.segments(parts, own)
        self.assertEqual(drawn[-1][:2], (perf_chart.OTHER, 1.0 + 2.0 + 3.0 + 4.0))
        page = perf_chart.hitch_svg(world, 5, own)
        self.assertIn("part10", page)
        self.assertIn(perf_chart.OTHER, page)
        for color in own.values():
            self.assertIn(color[4:-1] + ":", perf_chart.CSS)


class Ticks(unittest.TestCase):
    def test_a_stall_of_seconds_still_gets_about_eight_gridlines(self):
        self.assertEqual(perf_chart.y_ticks(80), list(range(0, 81, 10)))
        self.assertEqual(perf_chart.y_ticks(400), list(range(0, 401, 50)))
        self.assertEqual(perf_chart.y_ticks(6000), list(range(0, 6001, 1000)))


if __name__ == "__main__":
    unittest.main()
