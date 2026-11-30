#!/usr/bin/env python3
"""Build the ground for flying round Clarion: 20 by 20 km of hills, land cover and the
Clarion County Airport runway. The town itself, with its roads, buildings and trees, comes
from the driving map (track/clarion/clarion.json) and sits in the middle at the same place.

Writes into track/clarion/:
  flight.json         layout of the grid, the runway, the area the town map covers, credits
  flight_terrain.bin  ground heights, little-endian float32, row by row from north to south,
                      in metres above the town map's base height
  flight_cover.bin    land cover, one byte per height (see COVER below)

Downloads go into a cache folder and are reused on the next run:
    python3 tools/clarion/build_flight.py CACHE_DIR
Needs numpy and Pillow, and track/clarion/clarion.json from build_track.py.

Map data (c) OpenStreetMap contributors, ODbL. Heights: USGS 3D Elevation Program, public
domain. Land cover: NLCD 2021 (MRLC, USGS), public domain.
"""

import json
import math
import os
import sys
import urllib.parse
import urllib.request

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build_track import USER_AGENT, Projection, cached_overpass  # noqa: E402

OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "track", "clarion")
COVER_URL = ("https://www.mrlc.gov/geoserver/mrlc_display/NLCD_2021_Land_Cover_L48/wms")
COVER_LAYER = "NLCD_2021_Land_Cover_L48"

# Area in metres round the town map's origin, +x east, +z south. The airport is 4 to 5 km
# west of town, so the box leans west to keep both well inside it.
X_RANGE = (-12000.0, 8000.0)
Z_RANGE = (-10000.0, 10000.0)
CELL = 40.0  # Metres between heights. The town map has its own 10 m ground in the middle.
DEM_TILE_URL = ("https://prd-tnm.s3.amazonaws.com/StagedProducts/Elevation/1/TIFF/current/"
                "n42w080/USGS_1_n42w080.tif")
COVER_PIXELS = 1000

# Land cover in the game. NLCD display colours (as the map server draws them) to our codes.
OPEN, WOODS, WATER, TOWN, FIELD = 0, 1, 2, 3, 4
NLCD_COLOURS = {
    (71, 107, 160): WATER,  # 11 open water
    (221, 201, 201): TOWN, (216, 147, 130): TOWN, (237, 0, 0): TOWN, (170, 0, 0): TOWN,  # 21-24
    (178, 173, 163): OPEN,  # 31 barren
    (104, 170, 99): WOODS, (28, 99, 48): WOODS, (181, 201, 142): WOODS,  # 41-43 forest
    (204, 186, 124): OPEN, (226, 226, 193): OPEN,  # 52 shrub, 71 grassland
    (219, 216, 61): FIELD, (170, 112, 40): FIELD,  # 81 pasture, 82 crops
    (186, 216, 234): WOODS, (112, 163, 186): OPEN,  # 90 woody wetland, 95 marsh
}

# Runway: the OSM way tagged aeroway=runway, ref 06/24, at Clarion County Airport.
RUNWAY_BOX = (41.20, -79.47, 41.24, -79.42)
RUNWAY_WIDTH = 23.0  # 75 ft, as the airport's records give.
PAD_WIDTH = 90.0  # Flat grass either side of the runway, with the runway in the middle.
PAD_PAST = 60.0  # Flat ground past each end.
PAD_BLEND = 200.0  # The ground blends back to the real hills by this far from the pad.
TOWN_DROP = 2.0  # Our ground sits this far under the town map's ground where they overlap.
DEEP = -200.0  # Under the town map, out of the way of its own ground.


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit("usage: build_flight.py CACHE_DIR")
    cache = sys.argv[1]
    os.makedirs(cache, exist_ok=True)
    with open(os.path.join(OUT_DIR, "clarion.json")) as f:
        town = json.load(f)
    proj = Projection(tuple(town["origin"]))
    base = town["base_height"]
    t = town["terrain"]
    town_rect = (t["x0"], t["z0"], t["x0"] + (t["width"] - 1) * t["cell"], t["z0"] + (t["depth"] - 1) * t["cell"])

    north, west = proj.to_lat_lon(X_RANGE[0], Z_RANGE[0])
    south, east = proj.to_lat_lon(X_RANGE[1], Z_RANGE[1])
    box = (south, west, north, east)
    dem, dem_box = load_dem(cache, box)
    cover_img = load_grid(cached_image(cache, "flight_cover.png", COVER_URL, cover_query(box)), box, None)

    xs = np.arange(X_RANGE[0], X_RANGE[1] + 0.5, CELL)
    zs = np.arange(Z_RANGE[0], Z_RANGE[1] + 0.5, CELL)
    gx, gz = np.meshgrid(xs, zs)
    lat, lon = proj.to_lat_lon(gx, gz)
    ground = sample(dem, dem_box, lat, lon) - base
    cover = cover_codes(cover_img, box, lat, lon)

    runway = find_runway(cached_overpass(cache, "runway.json",
            '[out:json][timeout:60];way["aeroway"="runway"]["ref"="06/24"](%s,%s,%s,%s);out geom;' % RUNWAY_BOX), proj)
    # The runway's top: the highest ground under it and its pad, so no hill shows through.
    a, b = runway
    along = (b - a) / np.linalg.norm(b - a)
    side = np.array([-along[1], along[0]])
    length = float(np.linalg.norm(b - a))
    us = np.linspace(-PAD_PAST, length + PAD_PAST, 200)
    vs = np.linspace(-PAD_WIDTH / 2, PAD_WIDTH / 2, 9)
    px = a[0] + np.outer(us, along[0] * np.ones_like(vs)) + np.outer(np.ones_like(us), vs * side[0])
    pz = a[1] + np.outer(us, along[1] * np.ones_like(vs)) + np.outer(np.ones_like(us), vs * side[1])
    under = sample(dem, dem_box, *proj.to_lat_lon(px, pz)) - base
    top = float(under.max()) + 0.3
    print("runway %.0f m long, ground under it %.1f to %.1f m, top at %.1f m (%.0f m above sea)"
          % (length, under.min() + base, under.max() + base, top, top + base))

    # Flatten round the runway: pad at the top, blending out to the real ground.
    rel_x, rel_z = gx - a[0], gz - a[1]
    u = rel_x * along[0] + rel_z * along[1]
    v = rel_x * side[0] + rel_z * side[1]
    du = np.maximum(np.maximum(-PAD_PAST - u, u - length - PAD_PAST), 0.0)
    dv = np.maximum(np.abs(v) - PAD_WIDTH / 2, 0.0)
    gap = np.hypot(du, dv)
    s = np.clip(gap / PAD_BLEND, 0.0, 1.0)
    weight = 1.0 - s * s * (3.0 - 2.0 * s)
    pad_h = top - 0.25
    ground = ground * (1.0 - weight) + pad_h * weight
    cover[gap < PAD_BLEND * 0.3] = OPEN

    # Where the town map has its own ground, ours steps out of the way: just under it at the
    # edge, deep under it further in.
    x0, z0, x1, z1 = town_rect
    inside = (gx >= x0) & (gx <= x1) & (gz >= z0) & (gz <= z1)
    deep = (gx > x0 + CELL) & (gx < x1 - CELL) & (gz > z0 + CELL) & (gz < z1 - CELL)
    near_pad = gap < PAD_BLEND
    edge = inside & ~deep & ~near_pad
    town_h = np.fromfile(os.path.join(OUT_DIR, t["file"]), "<f4").reshape(t["depth"], t["width"])
    reach = int(CELL / t["cell"])
    for j, i in zip(*np.nonzero(edge)):
        ti = int(round((gx[j, i] - t["x0"]) / t["cell"]))
        tj = int(round((gz[j, i] - t["z0"]) / t["cell"]))
        patch = town_h[max(tj - reach, 0):tj + reach + 1, max(ti - reach, 0):ti + reach + 1]
        ground[j, i] = min(ground[j, i], float(patch.min())) - TOWN_DROP
    ground[deep & ~near_pad] = DEEP

    ground.astype("<f4").tofile(os.path.join(OUT_DIR, "flight_terrain.bin"))
    cover.astype(np.uint8).tofile(os.path.join(OUT_DIR, "flight_cover.bin"))
    real = ground[ground > DEEP + 1]
    data = {
        "name": "Clarion from the air",
        "origin": town["origin"],
        "base_height": base,
        "terrain": {"cell": CELL, "x0": float(xs[0]), "z0": float(zs[0]), "width": len(xs), "depth": len(zs),
                    "file": "flight_terrain.bin", "cover_file": "flight_cover.bin",
                    "lowest": round(float(real.min()), 2), "highest": round(float(real.max()), 2),
                    "deep": DEEP},
        "town_rect": [x0, z0, x1, z1],
        "cover_codes": {"open": OPEN, "woods": WOODS, "water": WATER, "town": TOWN, "field": FIELD},
        "runway": {"name": "Clarion County Airport, runway 06/24",
                   "a": [round(float(a[0]), 2), round(top, 2), round(float(a[1]), 2)],
                   "b": [round(float(b[0]), 2), round(top, 2), round(float(b[1]), 2)],
                   "width": RUNWAY_WIDTH, "pad_width": PAD_WIDTH, "pad_past": PAD_PAST,
                   "pad_bottom": round(float(under.min()) - 2.0, 2)},
        "credits": "Map data (c) OpenStreetMap contributors, ODbL. Heights: USGS 3DEP. "
                   "Land cover: NLCD 2021, MRLC/USGS.",
    }
    with open(os.path.join(OUT_DIR, "flight.json"), "w") as f:
        json.dump(data, f, indent=1)
    counts = np.bincount(cover.ravel(), minlength=5)
    print("%d x %d heights, %.0f to %.0f m above sea; cover open %d woods %d water %d town %d field %d"
          % (len(xs), len(zs), real.min() + base, real.max() + base, *counts))


def load_dem(cache: str, box):
    """Heights from the USGS 1 arc-second tile (about 30 m) that holds the whole area, cut
    down to the area. The live height server leaves holes in the north-west of it.
    Gives the grid and the box its outer pixel edges sit on."""
    path = cached_image(cache, "USGS_1_n42w080.tif", DEM_TILE_URL, None)
    image = Image.open(path)
    step_lon, step_lat = image.tag_v2[33550][:2]
    left, top = image.tag_v2[33922][3:5]
    s, w, n, e = box
    c0 = int(math.floor((w - left) / step_lon)) - 1
    c1 = int(math.ceil((e - left) / step_lon)) + 1
    r0 = int(math.floor((top - n) / step_lat)) - 1
    r1 = int(math.ceil((top - s) / step_lat)) + 1
    grid = np.array(image, dtype=np.float64)[r0:r1, c0:c1]
    if grid.min() < -100 or grid.max() > 2000:
        sys.exit("%s has holes in the area" % path)
    edges = (top - r1 * step_lat, left + c0 * step_lon, top - r0 * step_lat, left + c1 * step_lon)
    return grid, edges


def cover_query(box) -> str:
    s, w, n, e = box
    return urllib.parse.urlencode({
        "service": "WMS", "version": "1.1.1", "request": "GetMap", "layers": COVER_LAYER, "styles": "",
        "srs": "EPSG:4326", "bbox": "%s,%s,%s,%s" % (w, s, e, n),
        "width": COVER_PIXELS, "height": COVER_PIXELS, "format": "image/png"})


def cached_image(cache: str, name: str, url: str, query) -> str:
    path = os.path.join(cache, name)
    if not os.path.exists(path):
        request = urllib.request.Request(url + ("?" + query if query else ""), headers={"User-Agent": USER_AGENT})
        with urllib.request.urlopen(request, timeout=180) as response:
            payload = response.read()
        with open(path, "wb") as f:
            f.write(payload)
    return path


def load_grid(path: str, box, dtype):
    return np.array(Image.open(path).convert("RGB"))


def sample(grid: np.ndarray, box, lat, lon) -> np.ndarray:
    """Bilinear sample of a north-up lat/lon grid."""
    s, w, n, e = box
    rows, cols = grid.shape
    col = np.clip((lon - w) / (e - w) * cols - 0.5, 0, cols - 1.001)
    row = np.clip((n - lat) / (n - s) * rows - 0.5, 0, rows - 1.001)
    c0, r0 = col.astype(int), row.astype(int)
    fc, fr = col - c0, row - r0
    top = grid[r0, c0] * (1 - fc) + grid[r0, c0 + 1] * fc
    bottom = grid[r0 + 1, c0] * (1 - fc) + grid[r0 + 1, c0 + 1] * fc
    return top * (1 - fr) + bottom * fr


def cover_codes(image: np.ndarray, box, lat, lon) -> np.ndarray:
    """Land cover at each point: the commonest code in the 3 by 3 pixels round it."""
    s, w, n, e = box
    rows, cols = image.shape[:2]
    lookup = np.full(1 << 24, OPEN, dtype=np.uint8)
    for rgb, code in NLCD_COLOURS.items():
        lookup[(rgb[0] << 16) | (rgb[1] << 8) | rgb[2]] = code
    packed = (image[..., 0].astype(np.int64) << 16) | (image[..., 1].astype(np.int64) << 8) | image[..., 2]
    codes = lookup[packed]
    col = np.clip(((lon - w) / (e - w) * cols).astype(int), 1, cols - 2)
    row = np.clip(((n - lat) / (n - s) * rows).astype(int), 1, rows - 2)
    votes = np.zeros(lat.shape + (5,), dtype=np.int32)
    for dr in (-1, 0, 1):
        for dc in (-1, 0, 1):
            c = codes[row + dr, col + dc]
            for k in range(5):
                votes[..., k] += c == k
    return votes.argmax(axis=-1).astype(np.uint8)


def find_runway(osm: dict, proj: Projection):
    """The runway's two ends in local metres, from the way's first and last nodes."""
    ways = [e for e in osm["elements"] if e["type"] == "way" and e.get("geometry")]
    if not ways:
        sys.exit("runway 06/24 not found in the map data")
    g = ways[0]["geometry"]
    a = np.array(proj.to_local(g[0]["lat"], g[0]["lon"]))
    b = np.array(proj.to_local(g[-1]["lat"], g[-1]["lon"]))
    return a, b


if __name__ == "__main__":
    main()
