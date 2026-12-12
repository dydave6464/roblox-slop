"""Run: ~/.local/share/uv/tools/blender-mcp/bin/python -m unittest tests/test_studio_pick.py"""
import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / "tools"))
import studio

MAIN = {"id": "a", "name": "game", "placeId": studio.PLACE, "mode": "Edit"}
TWIN = {"id": "b", "name": "game", "placeId": studio.PLACE, "mode": "Edit"}
COPY = {"id": "c", "name": "test copy", "mode": "Edit"}


class Pick(unittest.TestCase):
    def test_takes_the_real_place_by_default(self):
        self.assertEqual(studio.pick([COPY, MAIN], None), MAIN)

    def test_takes_the_studio_you_name(self):
        self.assertEqual(studio.pick([MAIN, COPY], "c"), COPY)

    def test_never_guesses_between_two_windows_of_the_real_place(self):
        with self.assertRaisesRegex(SystemExit, "more than one"):
            studio.pick([MAIN, TWIN], None)

    def test_stops_when_the_named_studio_is_gone(self):
        with self.assertRaisesRegex(SystemExit, "not open"):
            studio.pick([MAIN], "c")

    def test_stops_when_the_place_is_not_open(self):
        with self.assertRaisesRegex(SystemExit, "not open"):
            studio.pick([COPY], None)

    def test_stops_during_play(self):
        with self.assertRaisesRegex(SystemExit, "Play"):
            studio.pick([{**MAIN, "mode": "Play"}], None)


if __name__ == "__main__":
    unittest.main()
