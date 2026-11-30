#!/usr/bin/env python3
"""Build the project website (GitHub Pages, served from docs/) from the app's data.

Generates, so that search engines and AI assistants can find and describe the app:
  docs/index.html            home page (with schema.org SoftwareApplication + FAQ data)
  docs/routes/index.html     every route
  docs/routes/<code>.html    one page per route: line drawing, stops, fares
  docs/sitemap.xml           for Google Search Console / Bing Webmaster Tools
  docs/llms.txt              plain-text summary for AI assistants
  docs/assets/               stylesheet, logo, fonts

Standard library only. Run after every route data change:

    python tool/build_site.py
"""

import html
import json
import math
import os
import re
import shutil

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.path.join(ROOT, "docs")
SITE = "https://cashewdevs.github.io/lugar-lang/"
REPO = "https://github.com/CashewDevs/lugar-lang"
RELEASES = REPO + "/releases/latest"
# Always the newest APK, downloaded straight away (every release attaches it under this name).
DOWNLOAD = REPO + "/releases/latest/download/lugar-lang.apk"
NAME = "Lugar Lang"
# Google Search Console ownership check (URL-prefix property for SITE). Must stay on the home page.
GOOGLE_VERIFICATION = "zv6xYDwEDwpi_XYIf7QhFeXEc46QscZW4TrBhew_gkY"

e = html.escape


def load(path):
    with open(os.path.join(ROOT, path), encoding="utf-8") as f:
        return json.load(f)


def app_version():
    with open(os.path.join(ROOT, "pubspec.yaml"), encoding="utf-8") as f:
        return re.search(r"^version:\s*([\d.]+)", f.read(), re.M).group(1)


def haversine(a, b):
    lat1, lon1, lat2, lon2 = map(math.radians, (a[0], a[1], b[0], b[1]))
    h = math.sin((lat2 - lat1) / 2) ** 2 + math.cos(lat1) * math.cos(lat2) * math.sin((lon2 - lon1) / 2) ** 2
    return 2 * 6371000 * math.asin(math.sqrt(h))


def length_km(path):
    return sum(haversine(path[i], path[i + 1]) for i in range(len(path) - 1)) / 1000


def fare(fares, kind, km):
    """Same rule as the app: base fare for the first km, then per started km, rounded."""
    t = fares["types"][kind]
    extra = max(0, math.ceil(km - t["base_km"] - 1e-6))
    value = t["base_fare"] + extra * t["per_km"]
    step = fares["rounding"]
    return round(value / step) * step


def peso(v):
    return f"₱{v:,.2f}".replace(".00", "")


def slug(code):
    return code.lower()


def stops_of(d):
    return (d["stops"], "Stops") if len(d.get("stops") or []) >= 2 else (d["waypoints"], "Landmarks")


def svg_line(route, width=640, height=360, pad=24):
    """A small drawing of the route: the first direction solid, the other dashed."""
    pts = [p for d in route["directions"] for p in d["path"]]
    lat0 = sum(p[0] for p in pts) / len(pts)
    k = math.cos(math.radians(lat0))
    xs = [p[1] * k for p in pts]
    ys = [p[0] for p in pts]
    span = max(max(xs) - min(xs), max(ys) - min(ys)) or 1e-6
    scale = min((width - 2 * pad) / (max(xs) - min(xs) or span), (height - 2 * pad) / (max(ys) - min(ys) or span))
    ox = (width - (max(xs) - min(xs)) * scale) / 2
    oy = (height - (max(ys) - min(ys)) * scale) / 2

    def xy(p):
        return (ox + (p[1] * k - min(xs)) * scale, height - (oy + (p[0] - min(ys)) * scale))

    parts = []
    for i, d in enumerate(reversed(route["directions"])):
        coords = " ".join(f"{x:.1f},{y:.1f}" for x, y in map(xy, d["path"]))
        last = i == len(route["directions"]) - 1
        style = 'class="line"' if last else 'class="line other"'
        parts.append(f'<polyline {style} points="{coords}"/>')
    first = route["directions"][0]["path"]
    (sx, sy), (ex, ey) = xy(first[0]), xy(first[-1])
    parts.append(f'<circle class="start" cx="{sx:.1f}" cy="{sy:.1f}" r="7"/>')
    parts.append(f'<circle class="end" cx="{ex:.1f}" cy="{ey:.1f}" r="8"/>')
    label = f"Drawing of jeepney route {route['code']}"
    return (f'<svg class="map" viewBox="0 0 {width} {height}" role="img" aria-label="{e(label)}">'
            + "".join(parts) + "</svg>")


def page(title, description, path, body, *, json_ld=None, image="assets/og.png", head=""):
    url = SITE + ("" if path == "index.html" else path)
    depth = path.count("/")
    base = "../" * depth
    ld = "".join(f'<script type="application/ld+json">{json.dumps(x, ensure_ascii=False)}</script>' for x in json_ld or [])
    return f"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{e(title)}</title>
<meta name="description" content="{e(description)}">
<link rel="canonical" href="{url}">
<meta name="theme-color" content="#1E6BFF">
<meta property="og:type" content="website">
<meta property="og:site_name" content="{NAME}">
<meta property="og:title" content="{e(title)}">
<meta property="og:description" content="{e(description)}">
<meta property="og:url" content="{url}">
<meta property="og:image" content="{SITE}{image}">
<meta property="og:image:secure_url" content="{SITE}{image}">
<meta property="og:image:type" content="image/png">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:image:alt" content="{NAME}: find the right jeepney in Metro Cebu">
<meta property="og:locale" content="en_PH">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="{e(title)}">
<meta name="twitter:description" content="{e(description)}">
<meta name="twitter:image" content="{SITE}{image}">
<link rel="icon" href="{base}favicon.ico" sizes="48x48">
<link rel="icon" href="{base}assets/favicon-96.png" type="image/png" sizes="96x96">
<link rel="icon" href="{base}assets/favicon-192.png" type="image/png" sizes="192x192">
<link rel="icon" href="{base}assets/logo.svg" type="image/svg+xml">
<link rel="apple-touch-icon" href="{base}assets/apple-touch-icon.png">
<link rel="alternate" type="text/plain" href="{SITE}llms.txt" title="Summary for AI assistants">
<link rel="stylesheet" href="{base}assets/site.css">
{head}{ld}
</head>
<body>
<header class="top"><a class="brand" href="{base}index.html"><img src="{base}assets/logo.svg" alt="" width="32" height="32"><span>{NAME}</span></a>
<nav><a href="{base}routes/index.html">Routes</a><a href="{REPO}">GitHub</a></nav></header>
<main>
{body}
</main>
<footer>
<p><a href="{base}PRIVACY.html">Privacy policy</a> · <a href="{base}TERMS.html">Terms of use</a> · <a href="{REPO}/issues">Contact (GitHub issues)</a> · <a href="{REPO}">Source code (MIT)</a></p>
<p>Route and map data © <a href="https://www.openstreetmap.org/copyright">OpenStreetMap</a> contributors (ODbL) · <a href="https://www.openstreetmap.org/fixthemap">Report a map problem</a>. Routes are unverified until checked on the street; fares are estimates. {NAME} is independent and not affiliated with the LTFRB, any operator or any business named here.</p>
</footer>
</body>
</html>
"""


def route_page(route, fares, reviews_url):
    code, name = route["code"], route["name"]
    kind = route["type"]
    modern = kind == "modern"
    dirs = route["directions"]
    sections = []
    summary_stops = []
    for d in dirs:
        km = length_km(d["path"])
        f = fare(fares, kind, km)
        names, label = stops_of(d)
        items = "".join(f"<li>{e(s['name'])}</li>" for s in names)
        if not summary_stops:
            summary_stops = [s["name"] for s in names]
        osm = (f' · <a href="https://www.openstreetmap.org/relation/{d["osm_relation"]}">line on OpenStreetMap</a>'
               if d.get("osm_relation") and d.get("path_source") == "osm" else
               " · line estimated by road-snapping")
        sections.append(f"""<section class="card">
<h2>{e(code)} {e(d['headsign'])}</h2>
<p class="meta">{km:.1f} km · end to end ≈ {peso(f)}{osm}</p>
<h3>{label} along the way</h3>
<ol class="stops">{items}</ol>
</section>""")
    first, last = summary_stops[0], summary_stops[-1]
    via = [s for s in summary_stops[1:-1]][:4]
    desc = (f"Jeepney {code} in Cebu: {name}. {'Modern' if modern else 'Traditional'} jeep, both directions, "
            f"from {first} to {last}" + (f" via {', '.join(via)}" if via else "") + ". Stops and fare estimate.")
    if len(desc) > 300:
        desc = desc[:297] + "..."
    note = f'<p class="note">{e(route["note"])}</p>' if route.get("note") else ""
    breadcrumb = {
        "@context": "https://schema.org", "@type": "BreadcrumbList",
        "itemListElement": [
            {"@type": "ListItem", "position": 1, "name": NAME, "item": SITE},
            {"@type": "ListItem", "position": 2, "name": "Routes", "item": SITE + "routes/index.html"},
            {"@type": "ListItem", "position": 3, "name": f"{code} {name}", "item": f"{SITE}routes/{slug(code)}.html"},
        ],
    }
    body = f"""<article>
<p class="crumbs"><a href="index.html">All routes</a></p>
<h1><span class="code">{e(code)}</span> {e(name)}</h1>
<p class="lead">{'Modern' if modern else 'Traditional'} jeepney in Metro Cebu, Philippines. Wait for jeeps showing <strong>{e(code)}</strong> on the signboard, and say <em>"Lugar lang!"</em> when you want to get off.</p>
<p class="pills"><span class="pill">{'Modern' if modern else 'Traditional'}</span><span class="pill warn">Unverified</span></p>
{note}
{svg_line(route)}
{''.join(sections)}
<section class="card soft">
<h2>Is this route right?</h2>
<p>Routes come from OpenStreetMap volunteers and riders, and are not yet checked on the street. If you ride {e(code)}, <a href="{e(reviews_url)}">vote or say what is different</a>.</p>
<p><a class="button" href="{DOWNLOAD}">Download {NAME} for Android</a> to plan trips with {e(code)}: where to wait, where to para and the fare.</p>
</section>
</article>"""
    return page(f"{code} jeepney route Cebu: {name} | {NAME}", desc, f"routes/{slug(code)}.html", body,
                json_ld=[breadcrumb]), desc


FAQ = [
    ("What is Lugar Lang?",
     "A free Android app for riding jeepneys in Metro Cebu. Tell it where you are going and it shows which jeep "
     "code to ride, where to wait, where to para (get off) and about how much the fare is."),
    ("Is Lugar Lang free?", "Yes. It is free, needs no account and is open source under the MIT license."),
    ("Does it work without internet?",
     "Yes. Routes, fares and place search are inside the app. Internet is only used for the map pictures, "
     "walking paths along the streets, online place search and update checks."),
    ("Which jeepney routes does it have?",
     "{count} routes around Metro Cebu, including Cebu City, Mandaue, Talisay, Minglanilla, Naga, Liloan and "
     "Lapu-Lapu, traditional and modern jeeps. The full list is on the routes page."),
    ("Where does the route data come from?",
     "Mostly from OpenStreetMap, mapped by volunteers, plus rider reports and news reports. Every route is "
     "marked unverified until it is checked on the street, and riders can vote on each route on GitHub."),
    ("What does \"Lugar lang\" mean?",
     "It is what riders in Cebu say to ask the jeepney driver to stop: \"just here, please\"."),
]


def home(data, fares, version):
    apk = os.path.join(ROOT, "lugar-lang.apk")
    size = f" (about {round(os.path.getsize(apk) / 1e6)} MB)" if os.path.exists(apk) else ""
    routes = data["routes"]
    count = len(routes)
    chips = "".join(f'<a class="chip" href="routes/{slug(r["code"])}.html">{e(r["code"])}</a>' for r in routes)
    faq_html = "".join(f"<details><summary>{e(q)}</summary><p>{e(a.format(count=count))}</p></details>" for q, a in FAQ)
    app_ld = {
        "@context": "https://schema.org", "@type": "MobileApplication",
        "name": NAME, "operatingSystem": "Android 7.0 or newer", "applicationCategory": "TravelApplication",
        "description": "Free, open-source jeepney trip planner for Metro Cebu, Philippines: which jeep to ride, "
                       "where to wait, where to para, and the fare. Works offline.",
        "url": SITE, "downloadUrl": DOWNLOAD, "installUrl": DOWNLOAD, "softwareVersion": version, "isAccessibleForFree": True,
        "offers": {"@type": "Offer", "price": "0", "priceCurrency": "PHP"},
        "image": SITE + "assets/og.png", "license": "https://opensource.org/licenses/MIT",
        "inLanguage": "en", "areaServed": "Metro Cebu, Philippines",
    }
    faq_ld = {
        "@context": "https://schema.org", "@type": "FAQPage",
        "mainEntity": [{"@type": "Question", "name": q,
                        "acceptedAnswer": {"@type": "Answer", "text": a.format(count=count)}} for q, a in FAQ],
    }
    body = f"""<section class="hero">
<img src="assets/logo.svg" alt="{NAME} logo" width="88" height="88">
<h1>Find the right jeepney in Metro Cebu</h1>
<p class="lead">{NAME} tells you which jeep to ride, where to wait, where to <em>para</em>, and about how much it costs. Free, no account, and it works even without internet.</p>
<p class="actions"><a class="button" href="{DOWNLOAD}">Download for Android</a><a class="button ghost" href="routes/index.html">Browse {count} routes</a></p>
<p class="small">Free · Android 7.0 or newer · Open source · <a href="#install">How to install</a></p>
</section>
<section class="grid">
<div class="card"><h2>Plans your trip</h2><p>Search a place or press on the map. See the walk to the jeep, which jeep code to ride, any transfer, and the walk at the end.</p></div>
<div class="card"><h2>Shows where to wait</h2><p>A pin marks the side of the road to stand on, and tells you if you need to cross first.</p></div>
<div class="card"><h2>Tells you when to para</h2><p>Your phone vibrates and pops up a reminder when your stop is near, even with the screen off.</p></div>
<div class="card"><h2>Estimates the fare</h2><p>Current LTFRB rates for traditional and modern jeeps, with the student, senior and PWD discount.</p></div>
<div class="card"><h2>Every route, both ways</h2><p>{count} jeepney routes with their stops: Cebu City, Mandaue, Talisay, Minglanilla, Naga, Liloan and Lapu-Lapu.</p></div>
<div class="card"><h2>Riders keep it right</h2><p>Routes are community data. Riders vote on each route and report what is different.</p></div>
</section>
<section>
<h2>Jeepney routes</h2>
<p class="chips">{chips}</p>
</section>
<section id="install" class="card">
<h2>How to install</h2>
<ol class="steps">
<li>On your Android phone, tap <a href="{DOWNLOAD}"><strong>Download for Android</strong></a>. The file <strong>lugar-lang.apk</strong>{size} starts downloading right away.</li>
<li>When it finishes, tap the download notification, or open it from your browser's downloads or the <em>Files</em> app.</li>
<li>If Android asks, allow your browser to <strong>install unknown apps</strong>, then go back.</li>
<li>Tap <strong>Install</strong>, then <strong>Open</strong>. Updates show up inside the app.</li>
</ol>
<p class="small">Not on the Play Store. Every version is also listed on <a href="{RELEASES}">GitHub</a>.</p>
</section>
<section class="faq">
<h2>Questions</h2>
{faq_html}
</section>"""
    title = f"{NAME}: Cebu jeepney routes and trip planner app"
    desc = ("Free Android app for riding jeepneys in Metro Cebu: which jeep code to ride, where to wait, where to "
            f"para and the fare. {count} routes, works offline, open source.")
    verify = f'<meta name="google-site-verification" content="{GOOGLE_VERIFICATION}">\n'
    return page(title, desc, "index.html", body, json_ld=[app_ld, faq_ld], head=verify)


def routes_index(data, descs):
    rows = "".join(
        f'<li><a href="{slug(r["code"])}.html"><span class="code">{e(r["code"])}</span> {e(r["name"])}</a>'
        f'<span class="small">{"Modern" if r["type"] == "modern" else "Traditional"}</span></li>'
        for r in data["routes"])
    body = f"""<h1>Cebu jeepney routes</h1>
<p class="lead">All {len(data['routes'])} jeepney routes in {NAME}, with their stops and fares. Updated {e(data['updated'])}. Every route is unverified until checked on the street.</p>
<ul class="route-list">{rows}</ul>"""
    return page(f"Cebu jeepney routes: all {len(data['routes'])} codes | {NAME}",
                "Every jeepney route in Metro Cebu in the Lugar Lang app: codes, where they go, stops and fares.",
                "routes/index.html", body)


def llms_txt(data, descs, version):
    lines = [
        f"# {NAME}",
        "",
        f"> {NAME} is a free, open-source Android app (version {version}) for riding jeepneys in Metro Cebu, "
        "Philippines. It plans trips (walk, jeep, optional transfers, walk), shows which jeepney code to ride, "
        "where to wait (which side of the road), where to para (get off) and the estimated fare. It works offline, "
        "needs no account, and its route data comes mostly from OpenStreetMap.",
        "",
        "Key facts:",
        f"- Download: {DOWNLOAD} (direct APK download; all versions: {RELEASES}; not on the Play Store)",
        f"- Website: {SITE}",
        f"- Source code: {REPO} (MIT license)",
        f"- {len(data['routes'])} jeepney routes, traditional and modern, data updated {data['updated']}",
        "- Fares (in effect since 2026-09-28): traditional ₱14 for the first 4 km + ₱2.00/km; modern ₱17 for the "
        "first 4 km + ₱2.40/km; 20% student/senior/PWD discount. Estimates; the fare guide in the jeep counts.",
        "- Routes are unverified community data; riders vote on each route via GitHub issues.",
        "- \"Lugar lang!\" is what Cebu riders say to ask the driver to stop.",
        "",
        "## Routes",
    ]
    for r in data["routes"]:
        lines.append(f"- [{r['code']} {r['name']}]({SITE}routes/{slug(r['code'])}.html): {descs[r['code']]}")
    lines += [
        "",
        "## Optional",
        f"- [Route data (JSON, ODbL)]({REPO}/blob/main/assets/data/routes.json)",
        f"- [Privacy policy]({SITE}PRIVACY.html)",
        f"- [Terms of use]({SITE}TERMS.html)",
    ]
    return "\n".join(lines) + "\n"


def sitemap(data):
    urls = ["", "routes/index.html", "PRIVACY.html", "TERMS.html"] + [f"routes/{slug(r['code'])}.html" for r in data["routes"]]
    items = "".join(f"<url><loc>{SITE}{u}</loc><lastmod>{data['updated']}</lastmod></url>" for u in urls)
    return f'<?xml version="1.0" encoding="UTF-8"?><urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">{items}</urlset>\n'


def write(path, text):
    full = os.path.join(DOCS, path)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    with open(full, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def main():
    data = load("assets/data/routes.json")
    fares = load("assets/data/fares.json")
    version = app_version()

    # Assets: stylesheet (tool/site.css), logo and the app's font.
    os.makedirs(os.path.join(DOCS, "assets", "fonts"), exist_ok=True)
    shutil.copy(os.path.join(ROOT, "tool", "site.css"), os.path.join(DOCS, "assets", "site.css"))
    shutil.copy(os.path.join(ROOT, "assets", "brand", "logo.svg"), os.path.join(DOCS, "assets", "logo.svg"))
    # Favicons made from assets/brand/icon.png (PNG/ICO, since Google Search needs a 48 px multiple).
    web = os.path.join(ROOT, "assets", "brand", "web")
    for name in ("favicon-48.png", "favicon-96.png", "favicon-192.png", "apple-touch-icon.png"):
        shutil.copy(os.path.join(web, name), os.path.join(DOCS, "assets", name))
    shutil.copy(os.path.join(web, "favicon.ico"), os.path.join(DOCS, "favicon.ico"))
    for w in ("Regular", "Bold", "ExtraBold"):
        shutil.copy(os.path.join(ROOT, "assets", "fonts", f"PlusJakartaSans-{w}.ttf"),
                    os.path.join(DOCS, "assets", "fonts", f"PlusJakartaSans-{w}.ttf"))
    shutil.copy(os.path.join(ROOT, "assets", "fonts", "OFL.txt"), os.path.join(DOCS, "assets", "fonts", "OFL.txt"))

    descs = {}
    for r in data["routes"]:
        reviews = f"{REPO}/issues?q=" + "is%3Aissue+label%3Aroute-review+%22Route+" + r["code"] + "%3A%22"
        text, descs[r["code"]] = route_page(r, fares, reviews)
        write(f"routes/{slug(r['code'])}.html", text)
    write("routes/index.html", routes_index(data, descs))
    write("index.html", home(data, fares, version))
    write("llms.txt", llms_txt(data, descs, version))
    write("sitemap.xml", sitemap(data))
    print(f"{len(data['routes'])} route pages + home, index, llms.txt, sitemap.xml -> docs/")


if __name__ == "__main__":
    main()
