#!/usr/bin/env python3
import pathlib
import sys
import unittest

sys.dont_write_bytecode = True
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
try:
    from PIL import Image, ImageChops
    import render
except ModuleNotFoundError as missing:
    if missing.name != 'PIL':
        raise
    render = None


@unittest.skipIf(render is None, 'drawing the icons needs Pillow')
class DrawnArt(unittest.TestCase):
    def test_every_committed_picture_is_what_the_generator_draws(self):
        for path, art in render.outputs():
            name = str(path.relative_to(render.REPO))
            if isinstance(art, str):
                self.assertEqual(path.read_text(), art, name)
                continue
            committed = Image.open(path)
            self.assertEqual((committed.mode, committed.size), (art.mode, art.size), name)
            worst = max(high for _, high in ImageChops.difference(committed.convert('RGBa'), art.convert('RGBa')).getextrema())
            self.assertLessEqual(worst, 3, name)

    def test_the_tab_mark_touches_both_sides_and_keeps_its_two_shapes_apart(self):
        mark = render.new_tab_mark(32).getchannel('A')
        left, top, right, bottom = mark.getbbox()
        self.assertEqual((left, right), (0, 32))
        self.assertGreaterEqual(bottom - top, 30)
        small = mark.resize((16, 16), Image.Resampling.LANCZOS)
        row = [small.getpixel((x, 9)) for x in range(16)]
        solid = [x for x, alpha in enumerate(row) if alpha > 160]
        between = row[solid[0]:solid[-1] + 1]
        self.assertLess(min(between), 110, row)


if __name__ == '__main__':
    unittest.main()
