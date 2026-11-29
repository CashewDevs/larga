#!/usr/bin/env python3
"""Build assets/data/places.json (offline place search) from Overture Maps Places.

Overture Maps Places is free, open data (no API key): mostly Meta (Facebook pages),
plus Microsoft, Foursquare and AllThePlaces. It has many Cebu shops, schools and
offices that OpenStreetMap lacks. Licenses: CDLA-Permissive-2.0 (Foursquare records
Apache-2.0, AllThePlaces CC0). Attribution: see NOTICE.md.

Step 1, download (needs the official Overture CLI, once, outside this stdlib script):

    python -m venv tool/.venv
    tool/.venv/Scripts/pip install overturemaps        (Windows; bin/pip on macOS/Linux)
    tool/.venv/Scripts/overturemaps download --bbox=123.82,10.22,124.00,10.42 \
        -f geojsonseq --type=place -o tool/cache/overture_places.geojsonl

Step 2, build (standard library only):

    python tool/build_places.py
"""

import argparse
import datetime as dt
import json
import math
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_INPUT = os.path.join(ROOT, 'tool', 'cache', 'overture_places.geojsonl')
OUTPUT = os.path.join(ROOT, 'assets', 'data', 'places.json')

MIN_CONFIDENCE = 0.6
DEDUP_METERS = 120
# Listings, not places someone rides a jeep to.
SKIP_CATEGORIES = {'real_estate_service', 'real_estate_agent', 'real_estate_developer'}
SKIP_NAME = re.compile(r'for sale|for rent|house (and|&) lot|lot for|condo for|rush sale|\bfs\b', re.I)


def norm(name):
    return re.sub(r'[^a-z0-9]+', ' ', name.lower()).strip()


def meters(a, b):
    lat = math.radians((a[0] + b[0]) / 2)
    dx = math.radians(b[1] - a[1]) * math.cos(lat) * 6371000
    dy = math.radians(b[0] - a[0]) * 6371000
    return math.hypot(dx, dy)


def label(category):
    return category.replace('_', ' ').capitalize() if category else None


def clean_name(name):
    # Some source names carry U+FFFD where a character was lost (e.g. an apostrophe).
    name = re.sub(r'\s+', ' ', name.replace('\ufffd', '')).strip(' -|,')
    return name


def read(path):
    with open(path, encoding='utf-8') as f:
        for line in f:
            line = line.strip()
            if line:
                yield json.loads(line)


def build(path):
    kept = []
    seen = {}  # normalized name -> indices in kept
    stats = {'read': 0, 'low_confidence': 0, 'skipped': 0, 'duplicate': 0}
    rows = []
    for feature in read(path):
        stats['read'] += 1
        p = feature['properties']
        confidence = p.get('confidence') or 0
        if confidence < MIN_CONFIDENCE:
            stats['low_confidence'] += 1
            continue
        name = clean_name(((p.get('names') or {}).get('primary')) or '')
        category = p.get('basic_category')
        if not (2 <= len(name) <= 70) or category in SKIP_CATEGORIES or SKIP_NAME.search(name):
            stats['skipped'] += 1
            continue
        lng, lat = feature['geometry']['coordinates'][:2]
        rows.append((confidence, name, round(lat, 5), round(lng, 5), label(category)))

    # Most confident first: that's also the search ranking within equal matches.
    rows.sort(key=lambda r: -r[0])
    for row in rows:
        key = norm(row[1])
        if any(meters(kept[i][2:4], row[2:4]) < DEDUP_METERS for i in seen.get(key, [])):
            stats['duplicate'] += 1
            continue
        seen.setdefault(key, []).append(len(kept))
        kept.append(row)
    return kept, stats


def release_of(path):
    try:
        with open(path + '.state', encoding='utf-8') as f:
            return json.load(f).get('last_release')
    except (OSError, ValueError):
        return None


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('input', nargs='?', default=DEFAULT_INPUT, help='Overture places as GeoJSON lines')
    args = parser.parse_args()
    if not os.path.exists(args.input):
        sys.exit(f'Missing {args.input}. Download it first (see --help).')

    kept, stats = build(args.input)
    categories = sorted({r[4] for r in kept if r[4]})
    cat_index = {c: i for i, c in enumerate(categories)}
    doc = {
        'version': 1,
        'revision': int(dt.datetime.now(dt.timezone.utc).strftime('%Y%m%d%H%M')),
        'source': f'Overture Maps Places {release_of(args.input) or ""}'.strip(),
        'license': 'CDLA-Permissive-2.0 (Foursquare records Apache-2.0, AllThePlaces CC0)',
        'categories': categories,
        # [name, lat, lng, category index or -1], most confident first
        'places': [[r[1], r[2], r[3], cat_index.get(r[4], -1)] for r in kept],
    }
    with open(OUTPUT, 'w', encoding='utf-8', newline='\n') as f:
        json.dump(doc, f, ensure_ascii=False, separators=(',', ':'))
    size = os.path.getsize(OUTPUT) / 1024
    print(f'{stats} -> {len(kept)} places, {size:.0f} KB -> {os.path.relpath(OUTPUT, ROOT)}')


if __name__ == '__main__':
    main()
