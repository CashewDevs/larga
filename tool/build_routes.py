#!/usr/bin/env python3
"""Lugar Lang route data pipeline (Python 3 standard library only).

Commands:
  discover          List OSM route relations in the Metro Cebu bbox -> tool/osm_relations.csv
  inspect ID [ID..] Stitch an OSM relation and print length / gaps / endpoints (debugging)
  build [--only C]  Build assets/data/routes.json from tool/routes_seed.json
  check             Compare seed waypoints with Nominatim; flag > 300 m (report only)

Data sources and their terms:
  OpenStreetMap via Overpass (ODbL), OSRM demo server, Nominatim (1 req/s max).
All HTTP responses are cached in tool/cache/ so re-runs don't hit the services again.
"""

import argparse
import csv
import datetime
import hashlib
import heapq
import json
import math
import os
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TOOL = os.path.join(ROOT, "tool")
CACHE = os.path.join(TOOL, "cache")
SEED = os.path.join(TOOL, "routes_seed.json")
OUT = os.path.join(ROOT, "assets", "data", "routes.json")
REL_CSV = os.path.join(TOOL, "osm_relations.csv")
GEO_REPORT = os.path.join(TOOL, "geocode_report.csv")

BBOX = (10.22, 123.82, 10.42, 124.00)  # south, west, north, east
USER_AGENT = "LugarLangRouteBuilder/0.1 (+https://github.com/CashewDevs/lugar-lang)"
OVERPASS = "https://overpass-api.de/api/interpreter"
OVERPASS_MIRRORS = ["https://overpass.kumi.systems/api/interpreter",
                    "https://overpass.private.coffee/api/interpreter"]
OSRM = "https://router.project-osrm.org"
NOMINATIM = "https://nominatim.openstreetmap.org"
MIN_INTERVAL = {"overpass": 1.0, "osrm": 1.0, "nominatim": 1.1}  # seconds between requests
SIMPLIFY_M = 5.0
GEOCODE_FLAG_M = 300.0
GAP_WARN_M = 60.0

_last_request = {}


# --------------------------------------------------------------------------- HTTP

def fetch(service, url, form=None):
    """GET (or POST form data) JSON with cache, rate limit and a proper User-Agent."""
    path = _cache_path(service, url, form)
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            return json.load(f)

    body = form.encode("utf-8") if form is not None else None
    req = urllib.request.Request(url, data=body, headers={
        "User-Agent": USER_AGENT, "Accept": "application/json"})
    payload = None
    for attempt in range(4):
        wait = MIN_INTERVAL[service] - (time.time() - _last_request.get(service, 0))
        if wait > 0:
            time.sleep(wait)
        try:
            with urllib.request.urlopen(req, timeout=180) as resp:
                payload = json.loads(resp.read().decode("utf-8"))
            break
        except (urllib.error.HTTPError, urllib.error.URLError, TimeoutError) as e:
            code = getattr(e, "code", None)
            if attempt < 3 and (code is None or code in (429, 500, 502, 503, 504)):
                print(f"  {service}: {e}; retrying", file=sys.stderr)
                time.sleep(5 * (attempt + 1))
                continue
            raise
        finally:
            _last_request[service] = time.time()

    os.makedirs(CACHE, exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(payload, f)
    return payload


def overpass(query):
    """Query Overpass; on failure try the public mirrors. Cached under the main endpoint's key."""
    form = "data=" + urllib.parse.quote(query)
    path = _cache_path("overpass", OVERPASS, form)
    last_error = None
    for endpoint in [OVERPASS] + OVERPASS_MIRRORS:
        try:
            data = fetch("overpass", endpoint, form)
            if endpoint != OVERPASS:
                os.replace(_cache_path("overpass", endpoint, form), path)
            return data
        except (urllib.error.HTTPError, urllib.error.URLError, TimeoutError) as e:
            print(f"  overpass {endpoint} failed ({e}); trying next mirror", file=sys.stderr)
            last_error = e
    raise last_error


# --------------------------------------------------------------------------- geometry

def haversine(a, b):
    """Distance in metres between (lat, lng) pairs."""
    lat1, lng1, lat2, lng2 = map(math.radians, (a[0], a[1], b[0], b[1]))
    h = math.sin((lat2 - lat1) / 2) ** 2 + math.cos(lat1) * math.cos(lat2) * math.sin((lng2 - lng1) / 2) ** 2
    return 2 * 6371008.8 * math.asin(math.sqrt(h))


def line_length(pts):
    return sum(haversine(pts[i], pts[i + 1]) for i in range(len(pts) - 1))


def _xy(p, lat0):
    return (p[1] * math.cos(math.radians(lat0)) * 111320.0, p[0] * 110574.0)


def simplify(pts, eps_m=SIMPLIFY_M):
    """Douglas-Peucker in a local metric projection (iterative)."""
    if len(pts) < 3:
        return list(pts)
    lat0 = sum(p[0] for p in pts) / len(pts)
    xy = [_xy(p, lat0) for p in pts]
    keep = [False] * len(pts)
    keep[0] = keep[-1] = True
    stack = [(0, len(pts) - 1)]
    while stack:
        s, e = stack.pop()
        (x1, y1), (x2, y2) = xy[s], xy[e]
        dx, dy = x2 - x1, y2 - y1
        seg2 = dx * dx + dy * dy
        best, idx = -1.0, -1
        for i in range(s + 1, e):
            px, py = xy[i]
            if seg2 == 0:
                d = math.hypot(px - x1, py - y1)
            else:
                t = max(0.0, min(1.0, ((px - x1) * dx + (py - y1) * dy) / seg2))
                d = math.hypot(px - (x1 + t * dx), py - (y1 + t * dy))
            if d > best:
                best, idx = d, i
        if best > eps_m:
            keep[idx] = True
            stack.append((s, idx))
            stack.append((idx, e))
    return [p for p, k in zip(pts, keep) if k]


def nearest_index(pts, p):
    return min(range(len(pts)), key=lambda i: haversine(pts[i], p))


# --------------------------------------------------------------------------- discover

def cmd_discover(_args):
    s, w, n, e = BBOX
    q = f"""[out:json][timeout:180];
(
  relation["type"="route"]["route"~"^(bus|share_taxi|minibus|jeepney|trolleybus)$"]({s},{w},{n},{e});
  relation["type"="route"]["name"~"[Jj]eep"]({s},{w},{n},{e});
  relation["type"="route_master"]({s},{w},{n},{e});
);
out tags;"""
    data = overpass(q)
    rows = []
    for el in data.get("elements", []):
        t = el.get("tags", {})
        rows.append({
            "id": el["id"],
            "type": t.get("type", ""),
            "route": t.get("route", t.get("route_master", "")),
            "ref": t.get("ref", ""),
            "name": t.get("name", ""),
            "from": t.get("from", ""),
            "to": t.get("to", ""),
            "network": t.get("network", ""),
            "operator": t.get("operator", ""),
            "ptv": t.get("public_transport:version", ""),
        })
    rows.sort(key=lambda r: (r["ref"] or "~", r["type"], r["id"]))
    with open(REL_CSV, "w", newline="", encoding="utf-8") as f:
        wr = csv.DictWriter(f, fieldnames=list(rows[0].keys()) if rows else ["id"])
        wr.writeheader()
        wr.writerows(rows)
    print(f"{len(rows)} relations -> {os.path.relpath(REL_CSV, ROOT)}")
    for r in rows:
        print(f"{r['ref'] or '-':6} {r['id']:>10} {r['type']:12} {r['route']:10} ptv={r['ptv'] or '?':2} {r['name']}")


# --------------------------------------------------------------------------- OSM relation geometry

def _relation_query(rel_id):
    return f"[out:json][timeout:180];relation({rel_id});out geom;"


def _cache_path(service, url, form):
    key = hashlib.sha256((url + "\n" + (form or "")).encode("utf-8")).hexdigest()[:24]
    return os.path.join(CACHE, f"{service}-{key}.json")


def prefetch_relations(ids):
    """Fetch every uncached relation in ONE Overpass request and cache each one separately."""
    missing = [i for i in dict.fromkeys(ids)
               if not os.path.exists(_cache_path("overpass", OVERPASS, "data=" + urllib.parse.quote(_relation_query(i))))]
    if not missing:
        return
    print(f"fetching {len(missing)} relations from Overpass in one request...")
    data = overpass(f"[out:json][timeout:300];relation(id:{','.join(map(str, missing))});out geom;")
    os.makedirs(CACHE, exist_ok=True)
    for el in data.get("elements", []):
        if el["type"] == "relation":
            path = _cache_path("overpass", OVERPASS, "data=" + urllib.parse.quote(_relation_query(el["id"])))
            with open(path, "w", encoding="utf-8") as f:
                json.dump({"elements": [el]}, f)


def relation_ways(rel_id):
    data = overpass(_relation_query(rel_id))
    rels = [el for el in data.get("elements", []) if el["type"] == "relation"]
    if not rels:
        raise ValueError(f"relation {rel_id} not found")
    ways = []
    for m in rels[0].get("members", []):
        if m["type"] != "way" or "geometry" not in m:
            continue
        if m.get("role", "") in ("platform", "platform_entry_only", "platform_exit_only", "stop"):
            continue
        ways.append([(g["lat"], g["lon"]) for g in m["geometry"]])
    return rels[0].get("tags", {}), ways


STOP_ROLES = ("platform", "platform_entry_only", "platform_exit_only", "stop", "stop_entry_only", "stop_exit_only")
STOP_MAX_M = 40.0  # a stop farther than this from the direction's line belongs to another branch
STOP_MERGE_M = 35.0  # stop + platform pairs and both-side platforms collapse into one stop


def relation_stop_nodes(rel_id):
    """Stop/platform nodes of a relation in member order: [(node id, (lat, lng))]."""
    data = overpass(_relation_query(rel_id))
    rels = [el for el in data.get("elements", []) if el["type"] == "relation"]
    out = []
    for m in rels[0].get("members", []) if rels else []:
        if m["type"] == "node" and m.get("role", "") in STOP_ROLES and "lat" in m:
            out.append((m["ref"], (m["lat"], m["lon"])))
    return out


_stop_names = {}


def prefetch_stop_names(rel_ids):
    """Names of every stop node of these relations, in one Overpass request (cached)."""
    ids = sorted({nid for r in dict.fromkeys(rel_ids) for nid, _ in relation_stop_nodes(r)})
    if not ids:
        return
    data = overpass(f"[out:json][timeout:180];node(id:{','.join(map(str, ids))});out tags;")
    for el in data.get("elements", []):
        tags = el.get("tags", {})
        _stop_names[el["id"]] = tags.get("name") or tags.get("name:en") or tags.get("official_name")


def direction_stops(path, rel_id):
    """The relation's stops that lie on this direction's line, in travel order, merged when close."""
    placed = []
    for nid, p in relation_stop_nodes(rel_id):
        along, off = project_on_path(path, p)
        if off <= STOP_MAX_M:
            placed.append((along, nid, p))
    placed.sort()
    stops = []
    for along, nid, p in placed:
        name = _stop_names.get(nid)
        if stops and along - stops[-1]["_along"] < STOP_MERGE_M:
            if name and not stops[-1]["name"]:
                stops[-1]["name"] = name
            continue
        stops.append({"_along": along, "name": name, "lat": round(p[0], 5), "lng": round(p[1], 5)})
    for s in stops:
        del s["_along"]
    return stops


def stitch(ways):
    """Join ways in member order into one line, flipping each way so it continues from the last end."""
    if not ways:
        return [], []
    line = list(ways[0])
    gaps = []
    for i, way in enumerate(ways[1:], start=1):
        w = list(way)
        if i == 1:
            # The first way's orientation is unknown: pick the best of the four joins.
            options = [
                (haversine(line[-1], w[0]), False, False),
                (haversine(line[-1], w[-1]), False, True),
                (haversine(line[0], w[0]), True, False),
                (haversine(line[0], w[-1]), True, True),
            ]
            d, flip_line, flip_way = min(options)
            if flip_line:
                line.reverse()
        else:
            d_start, d_end = haversine(line[-1], w[0]), haversine(line[-1], w[-1])
            flip_way = d_end < d_start
            d = min(d_start, d_end)
        if flip_way:
            w.reverse()
        if d > GAP_WARN_M:
            gaps.append((i, round(d)))
        line.extend(w[1:] if d < 1.0 else w)
    return line, gaps


def cmd_inspect(args):
    prefetch_relations(args.ids)
    for rid in args.ids:
        tags, ways = relation_ways(rid)
        line, gaps = stitch(ways)
        print(f"relation {rid}: {tags.get('ref', '-')} {tags.get('name', '')}")
        print(f"  ways={len(ways)} points={len(line)} length={line_length(line) / 1000:.2f} km")
        if line:
            print(f"  start={line[0]} end={line[-1]} start-end={haversine(line[0], line[-1]):.0f} m")
        print(f"  gaps>{GAP_WARN_M:.0f} m: {gaps or 'none'}")


# --------------------------------------------------------------------------- build

WAYPOINT_MAX_M = 300.0  # a required landmark farther than this from a direction's path is dropped + reported
ENDPOINT_MAX_M = 500.0  # a direction's origin/terminus (often a barangay, not a single stop)
AUTO_LANDMARK_M = 120.0  # other master-list landmarks are attached when this close to the path
BUILD_REPORT = os.path.join(TOOL, "build_report.json")
ROUTE_INDEX = os.path.join(ROOT, "docs", "ROUTES.md")


def project_on_path(path, p):
    """Return (position along path in metres, distance from path in metres) for point p."""
    lat0 = p[0]
    px, py = _xy(p, lat0)
    best = (float("inf"), 0.0)
    along = 0.0
    for i in range(len(path) - 1):
        (x1, y1), (x2, y2) = _xy(path[i], lat0), _xy(path[i + 1], lat0)
        dx, dy = x2 - x1, y2 - y1
        seg = math.hypot(dx, dy)
        t = 0.0 if seg == 0 else max(0.0, min(1.0, ((px - x1) * dx + (py - y1) * dy) / (seg * seg)))
        d = math.hypot(px - (x1 + t * dx), py - (y1 + t * dy))
        if d < best[0]:
            best = (d, along + t * seg)
        along += seg
    return best[1], best[0]


MAJOR_ROADS = "^(trunk|primary|secondary|tertiary)$"
ROAD_WEIGHT = {"trunk": 1.0, "primary": 1.0, "secondary": 1.5, "tertiary": 5.0}
ROAD_SNAP_M = 400  # a waypoint is moved onto the nearest main road within this distance
SPUR_TOL_M = 15.0  # a line coming back within this distance of where it was ...
SPUR_MAX_M = 1500.0  # ... after at most this much driving made a spur or a loop


def road_point(p):
    """The nearest point on a main road to [p] (landmarks often sit beside the road: a town
    hall, a market). Routing through the landmark itself makes OSRM drive in and back out."""
    q = (f'[out:json][timeout:60];way["highway"~"{MAJOR_ROADS}"]'
         f'(around:{ROAD_SNAP_M},{p[0]:.6f},{p[1]:.6f});out geom tags;')
    best, best_d = p, float("inf")
    for el in overpass(q).get("elements", []):
        # Jeeps keep to the bigger roads: a side street must be much closer to win.
        weight = ROAD_WEIGHT.get(el.get("tags", {}).get("highway"), 3.0)
        g = [(n["lat"], n["lon"]) for n in el.get("geometry", [])]
        for a, b in zip(g, g[1:]):
            lat0 = p[0]
            (px, py), (ax, ay), (bx, by) = _xy(p, lat0), _xy(a, lat0), _xy(b, lat0)
            dx, dy = bx - ax, by - ay
            seg = dx * dx + dy * dy
            t = 0.0 if seg == 0 else max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / seg))
            cx, cy = ax + t * dx, ay + t * dy
            d = math.hypot(px - cx, py - cy) * weight
            if d < best_d:
                best_d, best = d, (a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1]))
    return best


def despur(path):
    """Removes out-and-back spurs and small loops: wherever the line returns within
    SPUR_TOL_M of a point it passed at most SPUR_MAX_M of driving earlier."""
    out, cum = [], []
    for p in path:
        if out:
            k = len(out) - 1
            cut = None
            while k >= 0 and cum[-1] - cum[k] <= SPUR_MAX_M:
                if cum[-1] - cum[k] > 3 * SPUR_TOL_M and haversine(out[k], p) <= SPUR_TOL_M:
                    cut = k
                k -= 1
            if cut is not None:
                del out[cut + 1:]
                del cum[cut + 1:]
                continue
        cum.append(cum[-1] + haversine(out[-1], p) if out else 0.0)
        out.append(p)
    return out


def via_point(seed, v):
    """An osrm_via entry: a landmark name (moved onto the nearest main road) or an exact
    road point {"lat": .., "lng": ..}."""
    if isinstance(v, dict):
        return (v["lat"], v["lng"])
    return road_point(landmark_point(seed, v))


def heading(a, b):
    """Compass bearing (degrees) from a to b."""
    (ax, ay), (bx, by) = _xy(a, a[0]), _xy(b, a[0])
    return round(math.degrees(math.atan2(bx - ax, by - ay))) % 360


def osrm_path(points, headed=False):
    """Road-snapped line through [points]. [headed]: snap each point to a road going the
    way the trip heads there, so on a divided road it takes the right carriageway instead
    of looping around a block to reach the other one."""
    coords = ";".join(f"{p[1]:.6f},{p[0]:.6f}" for p in points)
    url = f"{OSRM}/route/v1/driving/{coords}?overview=full&geometries=geojson&continue_straight=true"
    if headed and len(points) > 2:
        bearings = []
        for i, p in enumerate(points):
            prev, nxt = points[max(i - 1, 0)], points[min(i + 1, len(points) - 1)]
            bearings.append(f"{heading(prev, nxt)},60")
        url += "&bearings=" + ";".join(bearings)
    data = fetch("osrm", url)
    if data.get("code") != "Ok":
        raise ValueError(f"OSRM: {data.get('code')} {data.get('message', '')}")
    return [(c[1], c[0]) for c in data["routes"][0]["geometry"]["coordinates"]]


GRAPH_JOIN_M = 25.0  # way ends this close to another way are simply joined
GRAPH_BRIDGE_M = 1500.0  # gaps up to this long are bridged (and road-snapped with OSRM)
GRAPH_BRIDGE_COST = 4.0  # a bridged metre costs this much, so real ways win


def relation_graph_path(rel_id, origin, terminus, report, direction_id):
    """One direction through a relation whose ways are unordered or have gaps.

    Older (PTv1) relations hold both directions in one unordered set of ways: role
    "forward"/"backward" ways are used in one direction only, others both ways. The ways
    become a small directed graph, gaps between way ends become penalised "bridge" edges,
    and the cheapest path from the point nearest [origin] to the point nearest [terminus]
    is the route. Bridges longer than GRAPH_JOIN_M are then road-snapped with OSRM.
    """
    data = overpass(_relation_query(rel_id))
    rel = [el for el in data.get("elements", []) if el["type"] == "relation"][0]
    index, coords, adj = {}, [], {}

    def node(lat, lon):
        key = (round(lat, 7), round(lon, 7))
        if key not in index:
            index[key] = len(coords)
            coords.append((lat, lon))
        return index[key]

    def edge(a, b, w, bridge=False):
        adj.setdefault(a, []).append((b, w, bridge))

    ways = []
    for m in rel.get("members", []):
        if m["type"] != "way" or "geometry" not in m or m.get("role", "") in STOP_ROLES:
            continue
        ids = [node(g["lat"], g["lon"]) for g in m["geometry"]]
        role = m.get("role", "")
        for a, b in zip(ids, ids[1:]):
            w = haversine(coords[a], coords[b])
            if role != "backward":
                edge(a, b, w)
            if role != "forward":
                edge(b, a, w)
        ways.append(ids)

    # Bridges: from each way end to the nearest point of every other way within reach.
    for wi, ids in enumerate(ways):
        for end in (ids[0], ids[-1]):
            for wj, other in enumerate(ways):
                if wi == wj:
                    continue
                d, k = min((haversine(coords[end], coords[k]), k) for k in other)
                if 0 < d <= GRAPH_BRIDGE_M:
                    w = d if d <= GRAPH_JOIN_M else d * GRAPH_BRIDGE_COST
                    edge(end, k, w, d > GRAPH_JOIN_M)
                    edge(k, end, w, d > GRAPH_JOIN_M)

    def nearest(p):
        return min(range(len(coords)), key=lambda i: haversine(coords[i], p))

    start, goal = nearest(origin), nearest(terminus)
    dist, prev = {start: 0.0}, {}
    queue = [(0.0, start)]
    while queue:
        d, u = heapq.heappop(queue)
        if u == goal:
            break
        if d > dist.get(u, float("inf")):
            continue
        for v, w, bridge in adj.get(u, []):
            nd = d + w
            if nd < dist.get(v, float("inf")):
                dist[v] = nd
                prev[v] = (u, bridge)
                heapq.heappush(queue, (nd, v))
    if goal not in prev and goal != start:
        raise ValueError(f"no path through relation {rel_id}")

    hops = []
    v = goal
    while v != start:
        u, bridge = prev[v]
        hops.append((u, v, bridge))
        v = u
    hops.reverse()
    path, bridged = [coords[start]], []
    for u, v, bridge in hops:
        if bridge:
            gap = haversine(coords[u], coords[v])
            bridged.append(round(gap))
            path.extend(osrm_path([coords[u], coords[v]])[1:] + [coords[v]])
        else:
            path.append(coords[v])
    if bridged:
        report["warnings"].append(f"{direction_id}: bridged gaps in relation {rel_id} with OSRM: {bridged} m")
    return path


def slice_round_trip(path, terminus, half):
    """For PTv1 relations that hold both directions in one line: split at the point nearest the far terminus."""
    k = nearest_index(path, terminus)
    return path[:k + 1] if half == "out" else path[k:]


def load_seed():
    with open(SEED, encoding="utf-8") as f:
        return json.load(f)


def landmark_point(seed, name):
    lm = seed["landmarks"].get(name)
    if lm is None:
        raise KeyError(f"landmark '{name}' is not defined in routes_seed.json")
    return (lm["lat"], lm["lng"])


def build_direction(seed, route, d, report):
    origin = landmark_point(seed, d["from"])
    terminus = landmark_point(seed, d["to"])
    path, source = None, None

    if d.get("osm_relation") and d.get("osm_graph"):
        path = relation_graph_path(d["osm_relation"], origin, terminus, report, d["id"])
        source = "osm"
    elif d.get("osm_relation"):
        try:
            _tags, ways = relation_ways(d["osm_relation"])
            path, gaps = stitch(ways)
            if gaps:
                report["warnings"].append(f"{d['id']}: OSM relation {d['osm_relation']} has gaps {gaps}")
            if d.get("osm_half"):
                path = slice_round_trip(path, landmark_point(seed, d["osm_split_at"]), d["osm_half"])
            source = "osm"
        except Exception as e:  # fall through to OSRM
            report["warnings"].append(f"{d['id']}: OSM relation failed ({e}); using OSRM")
            path = None

    if not path or len(path) < 2:
        via = [via_point(seed, v) for v in d.get("osrm_via", [d["from"]] + route.get("landmarks", []) + [d["to"]])]
        path = despur(osrm_path(via, headed=True))
        source = "osrm"

    # Orient the line so it runs origin -> terminus (PTv2 from/to tags in Cebu are sometimes wrong).
    fwd = haversine(path[0], origin) + haversine(path[-1], terminus)
    rev = haversine(path[-1], origin) + haversine(path[0], terminus)
    if rev < fwd:
        path = list(reversed(path))
        report["warnings"].append(f"{d['id']}: path reversed to run {d['from']} -> {d['to']}")

    # Landmarks: the direction's endpoints + any listed for the route (reported if far from the line),
    # plus every landmark in the master list that lies within AUTO_LANDMARK_M of the line. Travel order.
    required = list(dict.fromkeys([d["from"]] + route.get("landmarks", []) + [d["to"]]))
    placed = []
    for name in seed["landmarks"]:
        p = landmark_point(seed, name)
        along, off = project_on_path(path, p)
        limit = ENDPOINT_MAX_M if name in (d["from"], d["to"]) else WAYPOINT_MAX_M if name in required else AUTO_LANDMARK_M
        if off <= limit:
            placed.append((along, name, p))
        elif name in required:
            report["off_path"].append({"direction": d["id"], "landmark": name, "distance_m": round(off)})
    placed.sort()
    waypoints = [{"name": n, "lat": round(p[0], 5), "lng": round(p[1], 5), "landmark": True} for _, n, p in placed]

    stops = direction_stops(path, d["osm_relation"]) if source == "osm" else []

    simple = simplify(path)
    report["stats"].append({"direction": d["id"], "source": source, "points_raw": len(path),
                            "points": len(simple), "stops": len(stops), "km": round(line_length(path) / 1000, 2)})
    return {
        "id": d["id"],
        "headsign": d["headsign"],
        "osm_relation": d.get("osm_relation"),
        "path_source": source,
        "waypoints": waypoints,
        # Stops mapped on OpenStreetMap (riders can still para anywhere it is safe).
        "stops": stops,
        "path": [[round(lat, 5), round(lng, 5)] for lat, lng in simple],
    }, source


def cmd_build(args):
    seed = load_seed()
    only = set(args.only.split(",")) if args.only else None
    report = {"warnings": [], "off_path": [], "stats": []}
    rel_ids = [d["osm_relation"] for r in seed["routes"] if not only or r["code"] in only
               for d in r["directions"] if d.get("osm_relation")]
    prefetch_relations(rel_ids)
    prefetch_stop_names(rel_ids)
    routes = []
    for route in seed["routes"]:
        if only and route["code"] not in only:
            continue
        print(f"{route['code']}: {route['name']}")
        dirs, used = [], set()
        for d in route["directions"]:
            out, source = build_direction(seed, route, d, report)
            dirs.append(out)
            used.add(source)
        if len(dirs) == 2 and haversine(tuple(dirs[0]["path"][0]), tuple(dirs[1]["path"][0])) < 300:
            report["warnings"].append(f"{route['code']}: both directions start at the same end; check the relations")
        sources = (["osm"] if "osm" in used else []) + (["osrm"] if "osrm" in used else []) + route.get("references", [])
        routes.append({
            "code": route["code"],
            "name": route["name"],
            "type": route.get("type", "traditional"),
            "verified": False,
            "sources": sources,
            # A caveat shown on the route page (e.g. an unconfirmed code).
            **({"note": route["note"]} if route.get("note") else {}),
            "directions": dirs,
        })

    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    # revision only ever goes up; the app's update check adopts downloaded data only when it is newer.
    revision = int(datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%d%H%M"))
    doc = {"version": 1, "revision": revision, "updated": datetime.date.today().isoformat(), "routes": routes}
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(doc, f, ensure_ascii=False, separators=(",", ":"))
    with open(BUILD_REPORT, "w", encoding="utf-8") as f:
        json.dump(report, f, ensure_ascii=False, indent=1)
    if not only:
        write_route_index(doc, report)

    for s in report["stats"]:
        print(f"  {s['direction']:16} {s['source']:5} {s['km']:6.2f} km  {s['points_raw']:5} -> {s['points']:4} pts"
              f"  {s['stops']:3} stops")
    for w in report["warnings"]:
        print("WARN", w)
    for o in report["off_path"]:
        print(f"OFF-PATH {o['direction']}: '{o['landmark']}' is {o['distance_m']} m from the line")
    print(f"{len(routes)} routes -> {os.path.relpath(OUT, ROOT)} ({os.path.getsize(OUT) / 1024:.0f} KB)")


def write_route_index(doc, report):
    """docs/ROUTES.md: one row per direction with a link to its source, for checking routes one by one."""
    km = {s["direction"]: s["km"] for s in report["stats"]}
    lines = [
        "# Route index",
        "",
        f"Generated by `tool/build_routes.py build` on {doc['updated']} (data revision {doc['revision']}). "
        f"{len(doc['routes'])} routes. Every route is **unverified** until checked on the street.",
        "",
        "- **OSM**: the line is the OpenStreetMap route relation linked in the table (open it to see the ways, "
        "stops and history; edit it on openstreetmap.org if it is wrong).",
        "- **OSRM**: no usable OSM relation; the line was snapped to roads through the listed landmarks, so it is a guess.",
        "- Landmarks are attached automatically when they lie within 120 m of the line (termini within 500 m).",
        "",
        "| Code | Route | Direction | km | Line from | Source | Landmarks along the way |",
        "|---|---|---|---:|---|---|---|",
    ]
    for r in doc["routes"]:
        for d in r["directions"]:
            rel = d.get("osm_relation")
            if d["path_source"] == "osm" and rel:
                src = f"[relation {rel}](https://www.openstreetmap.org/relation/{rel})"
            else:
                src = "road-snapped (OSRM)"
            marks = " → ".join(w["name"] for w in d["waypoints"])
            lines.append(f"| {r['code']} | {r['name']} | {d['headsign']} | {km.get(d['id'], '')} | "
                         f"{d['path_source'].upper()} | {src} | {marks} |")
    os.makedirs(os.path.dirname(ROUTE_INDEX), exist_ok=True)
    with open(ROUTE_INDEX, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")


# --------------------------------------------------------------------------- geocode check

def cmd_check(_args):
    seed = load_seed()
    s, w, n, e = BBOX
    used = list(seed["landmarks"])
    rows = []
    for name in used:
        lm = seed["landmarks"][name]
        q = lm.get("q", name + ", Cebu")
        url = f"{NOMINATIM}/search?" + urllib.parse.urlencode({
            "q": q, "format": "jsonv2", "limit": 1, "countrycodes": "ph",
            "viewbox": f"{w},{n},{e},{s}", "bounded": 1})
        res = fetch("nominatim", url)
        if not res:
            rows.append({"landmark": name, "query": q, "status": "NOT FOUND", "distance_m": "",
                         "seed": f"{lm['lat']},{lm['lng']}", "nominatim": "", "nominatim_name": ""})
            continue
        got = (float(res[0]["lat"]), float(res[0]["lon"]))
        dist = haversine((lm["lat"], lm["lng"]), got)
        rows.append({"landmark": name, "query": q, "status": "FLAG" if dist > GEOCODE_FLAG_M else "ok",
                     "distance_m": round(dist), "seed": f"{lm['lat']},{lm['lng']}",
                     "nominatim": f"{got[0]:.5f},{got[1]:.5f}", "nominatim_name": res[0].get("display_name", "")[:90]})
    with open(GEO_REPORT, "w", newline="", encoding="utf-8") as f:
        wr = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
        wr.writeheader()
        wr.writerows(rows)
    flagged = [r for r in rows if r["status"] != "ok"]
    print(f"{len(rows)} landmarks checked, {len(flagged)} flagged (> {GEOCODE_FLAG_M:.0f} m or not found) -> "
          f"{os.path.relpath(GEO_REPORT, ROOT)}")
    for r in flagged:
        print(f"  {r['status']:9} {r['landmark']:38} {str(r['distance_m']):>6} m  seed={r['seed']}  nominatim={r['nominatim']}  {r['nominatim_name']}")


def main():
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")  # Windows consoles default to cp1252
    ap =argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    sub.add_parser("discover").set_defaults(func=cmd_discover)
    p = sub.add_parser("inspect")
    p.add_argument("ids", nargs="+", type=int)
    p.set_defaults(func=cmd_inspect)
    p = sub.add_parser("build")
    p.add_argument("--only", help="comma-separated route codes")
    p.set_defaults(func=cmd_build)
    sub.add_parser("check").set_defaults(func=cmd_check)
    args = ap.parse_args()
    args.func(args)


if __name__ == "__main__":
    main()
