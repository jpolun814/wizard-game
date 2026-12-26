"""The log reader goes on past damage: a record that lost some of its fields, and a log that does not decompress (#390)."""
import contextlib
import io
import os
import tempfile
import unittest

import logs
import log_reader
import read_match


class Damage(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = folder.name

    def read(self, path):
        named = io.StringIO()
        with contextlib.redirect_stderr(named):
            records = list(log_reader.read(path))
        return records, named.getvalue()

    def test_a_wizard_record_that_lost_fields_is_left_out(self):
        for who, lost in enumerate(("kind", "name", "level"), 1):
            whole = logs.wizard(0.1, who)
            spliced = {k: v for k, v in whole.items() if k != lost}
            path = logs.write(self.folder, "match_" + lost, [whole, spliced, logs.wizard(0.2, who)])
            records, named = self.read(path)
            self.assertEqual([r["t"] for r in records], [0.1, 0.2], lost)
            self.assertIn(":2: damaged record left out", named)
            with contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(len(read_match.parse(path)["wz"]), 1)  # (one a half second)

    def test_a_duels_wizard_record_is_whole(self):
        duel = dict(t=0.1, type="wizard", who="person", x=0, y=0, vx=0, vy=0, stamina=100, max_stamina=100, drawing=False, floor=True)
        records, named = self.read(logs.write(self.folder, "duel_a", [duel]))
        self.assertEqual((records, named), ([duel], ""))

    def test_spliced_records_of_other_types_are_left_out_and_the_play_logs_own_are_not(self):
        play = dict(t=0.1, type="new", x=1, y=2, **{"class": "Fireball"})
        spliced = dict(t=0.2, type="new", id=3, owner=4, x=1, y=2, **{"class": "Fireball"})  # (it lost `shot`)
        records, named = self.read(logs.write(self.folder, "match_new", [play, spliced, dict(t=0.3, type="perf", frames=6)]))
        self.assertEqual(records, [play])
        self.assertEqual(named.count("damaged record left out"), 2)

    def test_a_performance_window_whose_parts_were_spliced_is_left_out(self):
        window = dict(t=0.1, type="perf", frames=6, gap_min=1.0, gap_mean=2.0, gap_max=3.0, context={}, parts={"brains": [1.0, 0.5]})
        spliced = dict(window, parts={"brains": [1.0, 0.5, 0.5]})
        hitch = dict(t=0.2, type="hitch", gap_ms=30.0, process_ms=1.0, physics_ms=1.0, cpu_ms=1.0, gpu_ms=1.0, context={}, parts={"brains": 1.0})
        mixed = dict(hitch, parts={"brains": [1.0, 0.5]})
        records, named = self.read(logs.write(self.folder, "perf_a", [window, spliced, hitch, mixed]))
        self.assertEqual(records, [window, hitch])
        self.assertIn(":2: damaged record left out", named)

    def test_a_log_that_does_not_decompress_gives_what_came_before(self):
        path = logs.write(self.folder, "match_bad", [logs.wizard(0.1)])
        with open(path, "ab") as f:
            f.write(b"this is no zstandard frame")
        records, named = self.read(path)
        self.assertEqual(len(records), 1)
        self.assertIn(path + ": does not decompress", named)

    def test_a_file_that_is_no_log_at_all_gives_nothing(self):
        path = os.path.join(self.folder, "perf_bad.jsonl.zst")
        with open(path, "wb") as f:
            f.write(bytes(100))
        records, named = self.read(path)
        self.assertEqual(records, [])
        self.assertIn("does not decompress", named)


if __name__ == "__main__":
    unittest.main()
