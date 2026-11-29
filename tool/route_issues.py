#!/usr/bin/env python3
"""Create one GitHub "route review" issue per route in assets/data/routes.json.

Riders vote on each route with reactions (thumbs up: rides like this, thumbs down:
wrong) and comment with details. The app reads the counts from the GitHub API
(Settings -> Route reviews) and matches issues to routes by their title,
"Route <CODE>: <name>".

Needs the GitHub CLI (`gh`), logged in with write access to the repository.
Routes that already have an issue are skipped, so it is safe to run after every
route data change.

    python tool/route_issues.py --dry-run
    python tool/route_issues.py
"""

import argparse
import json
import os
import subprocess
import sys
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ROUTES = os.path.join(ROOT, "assets", "data", "routes.json")
REPO = "CashewDevs/lugar-lang"
LABEL = "route-review"
ROUTE_INDEX_URL = f"https://github.com/{REPO}/blob/main/docs/ROUTES.md"


def gh(*args, input_text=None):
    result = subprocess.run(["gh", *args], input=input_text, capture_output=True, text=True, encoding="utf-8")
    if result.returncode != 0:
        sys.exit(f"gh {' '.join(args)} failed: {result.stderr.strip()}")
    return result.stdout


def title(route):
    return f"Route {route['code']}: {route['name']}"


def body(route):
    heads = " / ".join(d["headsign"] for d in route["directions"])
    kind = "modern" if route.get("type") == "modern" else "traditional"
    return f"""Is **{route['code']} ({route['name']})** right in Lugar Lang? ({kind} jeep, {heads})

**Vote with a reaction on this post:**
- 👍 you have ridden it and the route in Lugar Lang matches
- 👎 something is wrong

**Then comment** with what is different (streets, stops, terminals, the real code on the windshield) and roughly when you rode it.

You can check the route in the app (Routes tab, search `{route['code']}`) or in the [route list]({ROUTE_INDEX_URL}).

<sub>One issue per route, created by `tool/route_issues.py`. Lugar Lang reads the votes in Settings → Route reviews.</sub>
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--dry-run", action="store_true", help="list what would be created")
    args = parser.parse_args()

    with open(ROUTES, encoding="utf-8") as f:
        routes = json.load(f)["routes"]

    labels = json.loads(gh("label", "list", "--repo", REPO, "--json", "name", "--limit", "200"))
    if LABEL not in {l["name"] for l in labels} and not args.dry_run:
        gh("label", "create", LABEL, "--repo", REPO, "--color", "1E6BFF",
           "--description", "Riders vote on whether a route is right")

    existing = json.loads(gh("issue", "list", "--repo", REPO, "--label", LABEL, "--state", "all",
                             "--json", "title", "--limit", "500"))
    have = {i["title"].split(":")[0].removeprefix("Route ").strip() for i in existing}

    missing = [r for r in routes if r["code"] not in have]
    print(f"{len(routes)} routes, {len(have)} with an issue, {len(missing)} to create")
    for r in missing:
        if args.dry_run:
            print("would create:", title(r))
            continue
        url = gh("issue", "create", "--repo", REPO, "--title", title(r), "--label", LABEL,
                 "--body-file", "-", input_text=body(r)).strip()
        print(url)
        time.sleep(2)  # stay well under GitHub's limits for creating content


if __name__ == "__main__":
    main()
