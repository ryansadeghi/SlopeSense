"""Build offline relief grids and hillshade from Terrain Tiles. Requires Pillow and numpy."""
import json
import math
import subprocess
import sys
import tempfile
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import numpy as np
from PIL import Image

areas = {"Cypress Mountain": (49.39759, -123.20136, 9200),
         "Grouse Mountain": (49.37928, -123.07556, 6800),
         "Mt Seymour": (49.37188, -122.94443, 7800),
         "Whistler Blackcomb": (50.08075, -122.92828, 34000)}
lifts = {name: [] for name in areas}
for line in open(sys.argv[1]):
    if not line.startswith('{"geometry"') or not any(name in line for name in areas):
        continue
    feature = json.loads(line.rstrip().rstrip(","))
    p, g = feature["properties"], feature["geometry"]
    if p["status"] != "operating" or g["type"] != "LineString":
        continue
    for area in p["skiAreas"]:
        name = area["properties"]["name"]
        if name in areas:
            lifts[name].append(dict(name=p["name"] or "Lift", grade="lift",
                points=[[round(y, 5), round(x, 5)] for x, y, *_ in g["coordinates"]]))

def tile(key):
    z, x, y = key
    url = f"https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png"
    path = cache / f"{z}-{x}-{y}.png"
    if not path.exists():
        subprocess.run(["curl", "-fsSL", "--retry", "3", url, "-o", str(path)], check=True)
    rgb = np.array(Image.open(path), dtype=float)
    return rgb[:,:,0]*256 + rgb[:,:,1] + rgb[:,:,2]/256 - 32768

def generate(name, lat, lon, width):
    zoom = 12 if width < 10000 else 11
    scale = 256 * 2**zoom
    radius = width * scale / (2 * 40075017 * math.cos(math.radians(lat)))
    x = (lon+180)/360 * scale
    y = (1 - math.asinh(math.tan(math.radians(lat)))/math.pi)/2 * scale
    xs = range(int((x-radius)//256), int((x+radius)//256)+1)
    ys = range(int((y-radius)//256), int((y+radius)//256)+1)
    with ThreadPoolExecutor(5) as pool:
        tiles = list(pool.map(tile, [(zoom, i, j) for j in ys for i in xs]))
    data = np.block([tiles[i:i+len(xs)] for i in range(0,len(tiles),len(xs))])
    x -= xs.start*256
    y -= ys.start*256
    src = Image.fromarray(data.astype('float32'))
    def sample(n):
        return np.array(src.resize((n,n), Image.Resampling.BICUBIC,
            box=(x-radius,y-radius,x+radius,y+radius)))
    h = sample(1024)
    dy, dx = np.gradient(h, width/1024)
    light = (dx*.68 + dy*.52 + .58)/np.sqrt(1+dx*dx+dy*dy)
    slope = np.hypot(dx,dy)
    snow = np.clip((h - (1300 if zoom==11 else 750))/420 + slope*.36,0,1)
    tone = np.clip(.43*snow + .72*light - .08,0,1)
    contour = np.exp(-((h+25)%50-25)**2 / (1.2+width/1024*slope*.6)**2)
    rgb = np.stack([np.interp(tone,[0,.33,.63,.84,1],channel) for channel in
        [(37,91,167,219,254),(68,133,191,232,253),(99,155,211,244,251)]],axis=-1)
    rgb *= 1-.12*contour[:,:,None]
    Image.fromarray(rgb.astype('uint8')).save(f"SlopeSense/{name}-snow.jpg",quality=91)
    grid = np.rint(sample(257)).astype('<i2')
    assert grid.min() >= -10 and grid.max() > 1000
    Path(f"SlopeSense/{name}.dem").write_bytes(grid.tobytes())
    Path(f"SlopeSense/{name}-terrain.json").write_text(json.dumps(dict(
        lat=lat,lon=lon,width=width,lifts=lifts[name]),separators=(',',':'))+'\n')
    print(name, grid.min(), grid.max(), [lift["name"] for lift in lifts[name]])

with tempfile.TemporaryDirectory() as folder:
    cache = Path(folder)
    for name, params in areas.items():
        generate(name,*params)
