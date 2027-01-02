"""Validate the packaged trail, lift and relief assets without network access."""
import array
import json
import math
from pathlib import Path
import unittest

class TerrainTests(unittest.TestCase):
    def test_areas(self):
        root = Path(__file__).resolve().parents[1] / "SlopeSense"
        for name in ("Cypress Mountain", "Grouse Mountain", "Mt Seymour", "Whistler Blackcomb"):
            with self.subTest(name=name):
                meta = json.loads((root / (name+"-terrain.json")).read_text())
                runs = json.loads((root / (name+".json")).read_text())
                heights = array.array("h", (root / (name+".dem")).read_bytes())
                self.assertEqual(len(heights), 257*257)
                self.assertGreater(max(heights)-min(heights), 500)
                self.assertTrue((root / (name+"-snow.jpg")).read_bytes().startswith(bytes.fromhex("ffd8")))
                self.assertGreater(len(meta["lifts"]), 3)
                self.assertTrue(runs)
                for feature in runs + meta["lifts"]:
                    self.assertGreater(len(feature["points"]), 1)
                    for lat,lon in feature["points"]:
                        x = (lon-meta["lon"])*111319*math.cos(math.radians(meta["lat"]))
                        y = (meta["lat"]-lat)*111319
                        self.assertLess(max(abs(x),abs(y)),meta["width"]/2)

if __name__ == "__main__":
    unittest.main()
