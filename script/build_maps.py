#!/usr/bin/env python3
"""Builds the traffic map shapes in config/geo/ from Natural Earth (public domain).

Run once; the output is committed. Needs the three files below in one folder:
  ne_110m_admin_0_countries.geojson, ne_50m_admin_0_countries.geojson,
  ne_10m_admin_1_states_provinces.geojson
from https://github.com/nvkelso/natural-earth-vector/tree/master/geojson

  python3 script/build_maps.py /path/to/folder

The projections here must match TrafficMap::MAPS in app/models/traffic_map.rb.
"""
import json, math, os, sys

SRC = sys.argv[1]
OUT = os.path.join(os.path.dirname(__file__), "..", "config", "geo")
os.makedirs(OUT, exist_ok=True)

MAPS = {
    "world": dict(lng0=-180, lat0=84, scale=2.0, kx=1.0),
    "pk": dict(lng0=59.5, lat0=38.0, scale=30.0, kx=math.cos(math.radians(30))),
}

PROVINCES = {  # Natural Earth code -> (our code, display name). FATA merged into KP in 2018.
    "PK-GB": ("GB", "Gilgit-Baltistan"), "PK-KP": ("KP", "Khyber Pakhtunkhwa"),
    "PK-TA": ("KP", "Khyber Pakhtunkhwa"), "PK-BA": ("BA", "Balochistan"),
    "PK-PB": ("PB", "Punjab"), "PK-SD": ("SD", "Sindh"),
    "PK-JK": ("JK", "Azad Kashmir"), "PK-IS": ("IS", "Islamabad"),
}


def load(name):
    with open(os.path.join(SRC, name)) as f:
        return json.load(f)["features"]


def project(m, lng, lat):
    return ((lng - m["lng0"]) * m["scale"] * m["kx"], (m["lat0"] - lat) * m["scale"])


def rdp(points, eps):
    if len(points) < 3:
        return points
    (x1, y1), (x2, y2) = points[0], points[-1]
    dx, dy = x2 - x1, y2 - y1
    norm = math.hypot(dx, dy) or 1e-9
    best, idx = 0, 0
    for i in range(1, len(points) - 1):
        x, y = points[i]
        d = abs(dy * x - dx * y + x2 * y1 - y2 * x1) / norm
        if d > best:
            best, idx = d, i
    if best <= eps:
        return [points[0], points[-1]]
    return rdp(points[: idx + 1], eps)[:-1] + rdp(points[idx:], eps)


def path(m, geometry, eps, digits, min_ring=3):
    polys = geometry["coordinates"] if geometry["type"] == "MultiPolygon" else [geometry["coordinates"]]
    parts = []
    for poly in polys:
        for ring in poly:
            raw = [project(m, lng, lat) for lng, lat in ring]
            half = len(raw) // 2  # a closed ring starts and ends on one point: simplify two halves
            pts = rdp(raw[: half + 1], eps)[:-1] + rdp(raw[half:], eps)
            if len(pts) < min_ring:
                continue
            fmt = lambda v: f"{v:.{digits}f}".rstrip("0").rstrip(".") if digits else f"{v:.0f}"
            parts.append("M" + "L".join(f"{fmt(x)},{fmt(y)}" for x, y in pts) + "Z")
    return "".join(parts)


def code(p):
    c = p.get("ISO_A2_EH") or p.get("ISO_A2")
    return c if c and c != "-99" else None


# World: one path per country, Antarctica dropped.
world, countries = {}, {}
for f in load("ne_110m_admin_0_countries.geojson"):
    p, c = f["properties"], code(f["properties"])
    if not c or c == "AQ":
        continue
    d = path(MAPS["world"], f["geometry"], 0.35, 1)
    world[c] = world.get(c, "") + d
for f in load("ne_50m_admin_0_countries.geojson"):  # names and label points, incl. small countries
    p, c = f["properties"], code(f["properties"])
    # Some territories share a code with their country (Ashmore Is. = AU): keep the most populous.
    if c and c != "AQ" and p.get("POP_EST", 0) >= countries.get(c, {}).get("pop", -1):
        countries[c] = {"name": p["NAME"], "lat": round(p["LABEL_Y"], 3), "lng": round(p["LABEL_X"], 3), "pop": p.get("POP_EST", 0)}

# Pakistan close-up: provinces plus neighbours for context.
m = MAPS["pk"]
box = (55, 21, 84, 40)  # lng/lat window worth drawing
neighbours = ""
for f in load("ne_50m_admin_0_countries.geojson"):
    c = code(f["properties"])
    if c == "PK":
        continue
    xs = [pt[0] for poly in (f["geometry"]["coordinates"] if f["geometry"]["type"] == "MultiPolygon" else [f["geometry"]["coordinates"]]) for ring in poly for pt in ring]
    ys = [pt[1] for poly in (f["geometry"]["coordinates"] if f["geometry"]["type"] == "MultiPolygon" else [f["geometry"]["coordinates"]]) for ring in poly for pt in ring]
    if max(xs) < box[0] or min(xs) > box[2] or max(ys) < box[1] or min(ys) > box[3]:
        continue
    neighbours += path(m, f["geometry"], 1.2, 0)

provinces = {}
for f in load("ne_10m_admin_1_states_provinces.geojson"):
    p = f["properties"]
    if p.get("adm0_a3") != "PAK" or p.get("iso_3166_2") not in PROVINCES:
        continue
    key, name = PROVINCES[p["iso_3166_2"]]
    entry = provinces.setdefault(key, {"name": name, "d": ""})
    entry["d"] += path(m, f["geometry"], 0.9, 0)

with open(os.path.join(OUT, "world.json"), "w") as f:
    json.dump(world, f, separators=(",", ":"))
with open(os.path.join(OUT, "pakistan.json"), "w") as f:
    json.dump({"neighbours": neighbours, "provinces": provinces}, f, separators=(",", ":"))
for v in countries.values():
    v.pop("pop")
with open(os.path.join(OUT, "countries.json"), "w") as f:
    json.dump(countries, f, separators=(",", ":"), sort_keys=True)

for n in ("world.json", "pakistan.json", "countries.json"):
    print(n, os.path.getsize(os.path.join(OUT, n)), "bytes")
