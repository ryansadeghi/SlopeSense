"""Extract ODbL piste geometry from OpenSkiMap's line-delimited GeoJSON export."""
import json
import sys
from pathlib import Path
from collections import Counter

areas = {name: [] for name in ("Cypress Mountain", "Grouse Mountain", "Mt Seymour", "Whistler Blackcomb")}
with open(sys.argv[1], encoding="utf-8") as source:
    for line in source:
        if not line.startswith('{"geometry"') or not any(name in line for name in areas):
            continue
        feature = json.loads(line.rstrip().rstrip(","))
        properties, geometry = feature["properties"], feature["geometry"]
        if (geometry["type"] != "LineString" or properties["status"] != "operating"
                or "downhill" not in properties["uses"]):
            continue
        for area in properties["skiAreas"]:
            name = area["properties"]["name"]
            if name in areas:
                points = [[round(lat, 5), round(lon, 5)] for lon, lat, *_ in geometry["coordinates"]]
                areas[name].append(dict(name=properties["name"] or "", grade=properties["difficulty"] or "unknown", points=points))
for name, runs in areas.items():
    print(name, Counter(run["grade"] for run in runs))
    assert runs
    path = Path("SlopeSense") / (name + ".json")
    path.write_text("[\n" + ",\n".join(json.dumps(r, separators=(",", ":")) for r in runs) + "\n]\n")
