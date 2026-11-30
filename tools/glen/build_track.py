#!/usr/bin/env python3
"""Build the Watkins Glen short course from OpenStreetMap and USGS 3DEP heights.

The lap is the 2.45 mile, 7-turn short course: the Boot is left out, and the inner
loop (the bus stop, between the esses and the back straight) is in. Pit lane is not
part of the lap. The start line sits on the front straight, before The Ninety.

Writes track/glen/glen.json (centreline and trees) and track/glen/terrain.bin
(ground heights). The game reads only these two files, so it needs no network.

Downloads go into a cache folder and are reused on the next run:
    python3 tools/glen/build_track.py CACHE_DIR
Needs numpy and Pillow.

Map data (c) OpenStreetMap contributors, ODbL. Heights: USGS 3D Elevation Program,
public domain.
"""

import json
import math
import os
import sys
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET

import numpy as np
from PIL import Image, ImageDraw

USER_AGENT = "racer-hobby-game/0.1"
MAP_URL = "https://api.openstreetmap.org/api/0.6/map?bbox=-76.945,42.328,-76.905,42.348"
DEM_URL = "https://elevation.nationalmap.gov/arcgis/rest/services/3DEPElevation/ImageServer/exportImage"

# Driving order, one way each, from the outer loop back round to it.
# Relation 4872326, "Watkins Glen Short Course" (1992 on), without the pit lane.
# 428026652 is the inner loop, the bus stop. It replaces the old straight 343460633.
SHORT_WAYS = [
    "293208056",  # Outer Loop
    "293208060",  # Short Course, the chute that skips the Boot
    "293208070",
    "293208065",  # The Fast Lefthander
    "293208075",  # Front straight
    "293208067",  # The Ninety, turn 1
    "20163576",
    "293208063",  # The Esses
    "293208062",
    "293208064",
    "293208074",
    "428026652",  # Inner Loop, the bus stop
]
NINETY_WAY = "293208067"  # Turn 1 begins at this way's first node.
START_BEFORE_NINETY = 250.0  # Start line, metres before turn 1, on the front straight.
START_INTO_FILE = 80.0  # That line's distance along the saved centreline.

STEP = 2.0
ROAD_HALF_WIDTH = 7.0  # Wider than a town road, so a small mistake stays on the tarmac.
MIN_RADIUS = 16.0  # Tightest corner, so the inside edge of a 14 m road never folds.
HEIGHT_WINDOW = 20  # Points (40 m) of height smoothing. Takes out bumps, keeps the hills.
TERRAIN_CELL = 10.0
TERRAIN_PAD = 110.0  # Ground this far past the road, so a spin still has grass under it.
CARVE_FLAT = 20.0
CARVE_BLEND = 50.0
CARVE_DROP = 0.3
TREE_COUNT = 700
TREE_NEAR = 24.0  # Trunks stay off the road and the grass shoulder.
TREE_FAR = 80.0
SEED = 90
DEM_METRES = 10.0  # About this many metres per height-map pixel.


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit("usage: build_track.py CACHE_DIR")
    cache = sys.argv[1]
    os.makedirs(cache, exist_ok=True)
    repo = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    out_dir = os.path.join(repo, "track", "glen")
    os.makedirs(out_dir, exist_ok=True)

    nodes, ways = load_map(cached(cache, "map.osm", MAP_URL))
    lat_lon = chain(nodes, ways)
    origin = lat_lon[0]
    proj = Projection(origin)
    xz = np.array([proj.to_local(lat, lon) for lat, lon in lat_lon])
    print("route %.2f km, %d OSM points, %s" % (
            polyline_length(xz, True) / 1000.0, len(xz), "clockwise" if clockwise(xz) else "NOT clockwise"))
    if not clockwise(xz):
        sys.exit("the short course should run clockwise")

    points = resample(xz, STEP)
    points = smooth_corners(points)
    points = resample(points, STEP)
    length = polyline_length(points, True)
    print("centreline %.2f km, %d points, tightest corner %.1f m" % (
            length / 1000.0, len(points), min_radius(points)))

    bounds = track_bounds(points)
    dem = Dem(cached_dem(cache, proj, bounds))
    raw = np.array([dem.height(*proj.to_lat_lon(x, z)) for x, z in points])
    heights = smooth_loop(raw, HEIGHT_WINDOW)
    grade = np.abs(np.diff(np.append(heights, heights[0]))) / STEP
    print("road heights %.1f to %.1f m (%.0f m of hill), steepest grade %.1f %%" % (
            heights.min(), heights.max(), heights.max() - heights.min(), grade.max() * 100.0))
    if grade.max() > 0.12:
        sys.exit("a slope is steeper than 12%, which the car check rejects")

    ninety = proj.to_local(*nodes[ways[NINETY_WAY][0]])
    start_at = roll_to_start(points, heights, ninety)
    print("start line %.0f m before The Ninety" % start_at)

    terrain, layout = build_terrain(dem, proj, points, heights, bounds)
    base = float(math.floor(terrain.min() / 10.0) * 10.0 - 10.0)
    trees = place_trees(points, terrain, layout, base)
    print("terrain %d x %d, %d trees" % (layout["width"], layout["depth"], len(trees)))

    (terrain - base).astype("<f4").tofile(os.path.join(out_dir, "terrain.bin"))
    layout["file"] = "terrain.bin"
    data = {
        "name": "Watkins Glen short",
        "origin": [round(origin[0], 7), round(origin[1], 7)],
        "base_height": base,
        "step": STEP,
        "road_half_width": ROAD_HALF_WIDTH,
        "points": [round(float(v), 2) for p, h in zip(points, heights) for v in (p[0], h - base, p[1])],
        "bridges": [],
        "terrain": layout,
        "trees": trees,
        "credits": "Map data (c) OpenStreetMap contributors, ODbL. Heights: USGS 3DEP, public domain.",
    }
    with open(os.path.join(out_dir, "glen.json"), "w") as f:
        json.dump(data, f, separators=(",", ":"))
    print("wrote", out_dir)
    draw_preview(points, os.path.join(cache, "preview.png"))


# Map ------------------------------------------------------------------------------------------


def cached(cache: str, name: str, url: str) -> str:
    path = os.path.join(cache, name)
    if not os.path.exists(path):
        request = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
        with urllib.request.urlopen(request, timeout=120) as response:
            payload = response.read()
        with open(path, "wb") as f:
            f.write(payload)
    return path


def load_map(path: str):
    root = ET.parse(path).getroot()
    nodes = {n.attrib["id"]: (float(n.attrib["lat"]), float(n.attrib["lon"])) for n in root.findall("node")}
    ways = {}
    for w in root.findall("way"):
        ways[w.attrib["id"]] = [c.attrib["ref"] for c in w.findall("nd")]
    return nodes, ways


def chain(nodes: dict, ways: dict):
    """(lat, lon) round the lap, in driving order. The last point is not repeated."""
    points = []
    for wid in SHORT_WAYS:
        if wid not in ways:
            sys.exit("way %s is missing from the map" % wid)
        seq = [nodes[n] for n in ways[wid]]
        if points and seq[0] != points[-1]:
            sys.exit("way %s does not follow the one before it" % wid)
        points.extend(seq if not points else seq[1:])
    if points[0] != points[-1]:
        sys.exit("the short course does not close")
    return points[:-1]


class Projection:
    """Flat local metres: +x east, -z north, as Godot sees it."""

    def __init__(self, origin) -> None:
        self.lat0, self.lon0 = origin
        self.east = 111320.0 * math.cos(math.radians(self.lat0))
        self.north = 110574.0

    def to_local(self, lat, lon):
        return ((lon - self.lon0) * self.east, -(lat - self.lat0) * self.north)

    def to_lat_lon(self, x, z):
        return (self.lat0 - z / self.north, self.lon0 + x / self.east)


def clockwise(p: np.ndarray) -> bool:
    """True if the lap turns clockwise on the ground. x is east, and north is -z."""
    x, north = p[:, 0], -p[:, 1]
    area = float(np.dot(x, np.roll(north, -1)) - np.dot(np.roll(x, -1), north))
    return area < 0.0


# Centreline -----------------------------------------------------------------------------------


def polyline_length(p: np.ndarray, closed: bool) -> float:
    q = np.vstack([p, p[:1]]) if closed else p
    return float(np.linalg.norm(np.diff(q, axis=0), axis=1).sum())


def resample(p: np.ndarray, step: float) -> np.ndarray:
    q = np.vstack([p, p[:1]])
    seg = np.linalg.norm(np.diff(q, axis=0), axis=1)
    along = np.concatenate([[0.0], np.cumsum(seg)])
    count = int(round(along[-1] / step))
    d = np.arange(count) * (along[-1] / count)
    i = np.clip(np.searchsorted(along, d, side="right") - 1, 0, len(seg) - 1)
    t = (d - along[i]) / np.maximum(seg[i], 1e-9)
    return q[i] + (q[i + 1] - q[i]) * t[:, None]


def turn_radius(p: np.ndarray, span: int) -> np.ndarray:
    a = np.roll(p, span, axis=0)
    c = np.roll(p, -span, axis=0)
    ab = np.linalg.norm(p - a, axis=1)
    bc = np.linalg.norm(c - p, axis=1)
    ca = np.linalg.norm(a - c, axis=1)
    cross = np.abs((p - a)[:, 0] * (c - a)[:, 1] - (p - a)[:, 1] * (c - a)[:, 0])
    return ab * bc * ca / np.maximum(2.0 * cross, 1e-9)


def min_radius(p: np.ndarray) -> float:
    return float(min(turn_radius(p, s).min() for s in (2, 4, 8)))


def smooth_corners(p: np.ndarray) -> np.ndarray:
    """Light smoothing, then round off any corner tighter than MIN_RADIUS."""
    for _ in range(2):
        p = (np.roll(p, 1, axis=0) + 2 * p + np.roll(p, -1, axis=0)) / 4.0
    for _ in range(4000):
        r = np.minimum(turn_radius(p, 2), np.minimum(turn_radius(p, 4), turn_radius(p, 8)))
        tight = r < MIN_RADIUS
        if not tight.any():
            break
        near = tight.copy()
        for s in range(1, 6):
            near |= np.roll(tight, s) | np.roll(tight, -s)
        average = (np.roll(p, 1, axis=0) + np.roll(p, -1, axis=0)) / 2.0
        p = np.where(near[:, None], p + (average - p) * 0.5, p)
    return p


def smooth_loop(h: np.ndarray, window: int) -> np.ndarray:
    """Average heights along the lap. The paved road is graded; the raw hill is bumpier."""
    kernel = np.ones(window) / window
    for _ in range(3):
        padded = np.concatenate([h[-window:], h, h[:window]])
        h = np.convolve(padded, kernel, mode="same")[window:-window]
    return h


def roll_to_start(points: np.ndarray, heights: np.ndarray, ninety) -> float:
    """Put the start line START_INTO_FILE metres into the saved lap. Returns the gap to turn 1."""
    n = len(points)
    seg = np.linalg.norm(np.diff(np.vstack([points, points[:1]]), axis=0), axis=1)
    along = np.concatenate([[0.0], np.cumsum(seg)])
    turn = int(np.linalg.norm(points - np.array(ninety), axis=1).argmin())
    total = along[-1]
    start = (along[turn] - START_BEFORE_NINETY) % total
    target = (start - START_INTO_FILE) % total
    delta = (along[:-1] - target) % total
    origin = int(np.argmin(np.minimum(delta, total - delta)))
    # np.roll on the arrays in place via the caller's variables: reassign through a trick.
    points[:] = np.roll(points, -origin, axis=0)
    heights[:] = np.roll(heights, -origin)
    turn = (turn - origin) % n
    seg = np.linalg.norm(np.diff(np.vstack([points, points[:1]]), axis=0), axis=1)
    along = np.concatenate([[0.0], np.cumsum(seg)])
    return float((along[turn] - START_INTO_FILE) % along[-1])


# Ground ---------------------------------------------------------------------------------------


def track_bounds(points: np.ndarray):
    pad = TERRAIN_PAD + 40.0
    return (float(points[:, 0].min() - pad), float(points[:, 1].min() - pad),
            float(points[:, 0].max() + pad), float(points[:, 1].max() + pad))


def cached_dem(cache: str, proj: Projection, bounds) -> str:
    path = os.path.join(cache, "dem.tif")
    x0, z0, x1, z1 = bounds
    south, west = proj.to_lat_lon(x0, z1)  # z grows south, so the south edge is z1.
    north, east = proj.to_lat_lon(x1, z0)
    # One pixel about every DEM_METRES, and at least a few pixels of overlap.
    width = max(32, int(math.ceil((east - west) * proj.east / DEM_METRES)))
    height = max(32, int(math.ceil((north - south) * proj.north / DEM_METRES)))
    if not os.path.exists(path):
        query = urllib.parse.urlencode({
            "bbox": "%s,%s,%s,%s" % (west, south, east, north), "bboxSR": 4326, "imageSR": 4326,
            "size": "%d,%d" % (width, height), "format": "tiff", "pixelType": "F32", "noData": -9999,
            "interpolation": "RSP_BilinearInterpolation", "compression": "None", "f": "image"})
        request = urllib.request.Request(DEM_URL + "?" + query, headers={"User-Agent": USER_AGENT})
        with urllib.request.urlopen(request, timeout=120) as response:
            payload = response.read()
        with open(path, "wb") as f:
            f.write(payload)
    meta = os.path.join(cache, "dem.json")
    if not os.path.exists(meta):
        with open(meta, "w") as f:
            json.dump({"west": west, "south": south, "east": east, "north": north,
                    "width": width, "height": height}, f)
    return path


class Dem:
    def __init__(self, path: str) -> None:
        meta_path = os.path.join(os.path.dirname(path), "dem.json")
        with open(meta_path) as f:
            meta = json.load(f)
        self.grid = np.array(Image.open(path), dtype=np.float64)
        if self.grid.shape != (meta["height"], meta["width"]) or (self.grid < -1000).any():
            sys.exit("height map has the wrong size or holes")
        self.west, self.north = meta["west"], meta["north"]
        self.dlon = (meta["east"] - meta["west"]) / meta["width"]
        self.dlat = (meta["north"] - meta["south"]) / meta["height"]

    def height(self, lat: float, lon: float) -> float:
        return float(self.heights(np.array([lat]), np.array([lon]))[0])

    def heights(self, lat: np.ndarray, lon: np.ndarray) -> np.ndarray:
        col = np.clip((lon - self.west) / self.dlon - 0.5, 0, self.grid.shape[1] - 1.001)
        row = np.clip((self.north - lat) / self.dlat - 0.5, 0, self.grid.shape[0] - 1.001)
        c0, r0 = col.astype(int), row.astype(int)
        fc, fr = col - c0, row - r0
        g = self.grid
        top = g[r0, c0] * (1 - fc) + g[r0, c0 + 1] * fc
        bottom = g[r0 + 1, c0] * (1 - fc) + g[r0 + 1, c0 + 1] * fc
        return top * (1 - fr) + bottom * fr


def build_terrain(dem: Dem, proj: Projection, points: np.ndarray, heights: np.ndarray, bounds):
    x0 = math.floor(bounds[0] / TERRAIN_CELL) * TERRAIN_CELL
    z0 = math.floor(bounds[1] / TERRAIN_CELL) * TERRAIN_CELL
    x1 = math.ceil(bounds[2] / TERRAIN_CELL) * TERRAIN_CELL
    z1 = math.ceil(bounds[3] / TERRAIN_CELL) * TERRAIN_CELL
    xs = np.arange(x0, x1 + 0.1, TERRAIN_CELL)
    zs = np.arange(z0, z1 + 0.1, TERRAIN_CELL)
    gx, gz = np.meshgrid(xs, zs)
    lat, lon = proj.to_lat_lon(gx, gz)
    ground = dem.heights(lat, lon)

    near = np.full(ground.shape, np.inf)
    road_h = np.zeros(ground.shape)
    reach = int(math.ceil(CARVE_BLEND / TERRAIN_CELL)) + 1
    for (px, pz), ph in zip(points, heights):
        ci = int(round((px - x0) / TERRAIN_CELL))
        ri = int(round((pz - z0) / TERRAIN_CELL))
        r_lo, r_hi = max(ri - reach, 0), min(ri + reach + 1, len(zs))
        c_lo, c_hi = max(ci - reach, 0), min(ci + reach + 1, len(xs))
        if r_lo >= r_hi or c_lo >= c_hi:
            continue
        d = np.hypot(gx[r_lo:r_hi, c_lo:c_hi] - px, gz[r_lo:r_hi, c_lo:c_hi] - pz)
        block = near[r_lo:r_hi, c_lo:c_hi]
        closer = d < block
        block[closer] = d[closer]
        road_h[r_lo:r_hi, c_lo:c_hi][closer] = ph

    t = np.clip((near - CARVE_FLAT) / (CARVE_BLEND - CARVE_FLAT), 0.0, 1.0)
    weight = 1.0 - t * t * (3.0 - 2.0 * t)
    carved = ground * (1.0 - weight) + (road_h - CARVE_DROP) * weight
    layout = {"cell": TERRAIN_CELL, "x0": float(x0), "z0": float(z0), "width": len(xs), "depth": len(zs)}
    return carved, layout


def terrain_height(terrain: np.ndarray, layout: dict, x: float, z: float) -> float:
    c = min(max((x - layout["x0"]) / layout["cell"], 0.0), layout["width"] - 1.001)
    r = min(max((z - layout["z0"]) / layout["cell"], 0.0), layout["depth"] - 1.001)
    c0, r0 = int(c), int(r)
    fc, fr = c - c0, r - r0
    top = terrain[r0, c0] * (1 - fc) + terrain[r0, c0 + 1] * fc
    bottom = terrain[r0 + 1, c0] * (1 - fc) + terrain[r0 + 1, c0 + 1] * fc
    return float(top * (1 - fr) + bottom * fr)


def place_trees(points: np.ndarray, terrain: np.ndarray, layout: dict, base: float):
    """Trees beside the road, never on it. Each one is x, height, z, scale."""
    rng = np.random.default_rng(SEED)
    step = max(1, len(points) // TREE_COUNT)
    trees = []
    for i in range(0, len(points), step):
        direction = points[(i + 1) % len(points)] - points[(i - 1) % len(points)]
        norm = np.linalg.norm(direction)
        if norm < 1e-6:
            continue
        right = np.array([direction[1], -direction[0]]) / norm
        side = right if rng.random() < 0.5 else -right
        distance = rng.uniform(TREE_NEAR, TREE_FAR)
        x, z = points[i] + side * distance
        if not (layout["x0"] < x < layout["x0"] + (layout["width"] - 1) * layout["cell"]
                and layout["z0"] < z < layout["z0"] + (layout["depth"] - 1) * layout["cell"]):
            continue
        # A second check, in case the bend put this trunk back onto the road.
        if np.linalg.norm(points - np.array([x, z]), axis=1).min() < TREE_NEAR:
            continue
        y = terrain_height(terrain, layout, x, z)
        trees.append([round(float(x), 2), round(float(y - base), 2), round(float(z), 2),
                round(float(rng.uniform(0.7, 1.3)), 2)])
    return trees


def draw_preview(points: np.ndarray, path: str) -> None:
    """A small map, north up, with the start in red. For checking the shape, not for the game."""
    span = 900
    pad = 20
    x0, z0 = points[:, 0].min(), points[:, 1].min()
    x1, z1 = points[:, 0].max(), points[:, 1].max()
    scale = (span - 2 * pad) / max(x1 - x0, z1 - z0)
    image = Image.new("RGB", (span, span), (236, 240, 232))
    draw = ImageDraw.Draw(image)

    def pix(p):
        return (pad + (p[0] - x0) * scale, pad + (p[1] - z0) * scale)

    flat = [coord for p in points for coord in pix(p)]
    draw.line(flat + list(pix(points[0])), fill=(40, 40, 44), width=4)
    sx, sy = pix(points[int(START_INTO_FILE / STEP)])
    draw.ellipse((sx - 6, sy - 6, sx + 6, sy + 6), fill=(180, 30, 30))
    image.save(path)


if __name__ == "__main__":
    main()
