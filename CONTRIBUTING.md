# Developer guide

For people who want to build Lugar Lang, fix a route or contribute code. Users: see the [README](README.md).

## Build and run

Requirements: Flutter stable (Dart 3), Android SDK with platform 37, a phone or emulator running Android 7.0 or newer (minSdk 24).

```bash
flutter pub get
flutter run
```

After changing native config (Gradle, AndroidManifest, launcher icons), stop the app and run `flutter run` again. A hot restart is not enough.

## Checks

Run both before every commit:

```bash
flutter analyze
flutter test
```

To review the design without a phone, render the main screens (light, dark, and a small phone with large text) to `build/screenshots/`:

```bash
flutter test tool/screenshots_test.dart
```

Map tiles stay blank in these renders because tests have no network.

## Architecture

MVVM with plain `ChangeNotifier`s, no state-management package:

| Folder | Contents |
|---|---|
| `lib/models/` | Plain data: routes, trips, fares, places |
| `lib/services/` | Data loading, the trip planner, HTTP clients (walking paths, Nominatim, GitHub releases), location, notifications |
| `lib/viewmodels/` | `ChangeNotifier`s the views listen to |
| `lib/views/` | Screens and widgets |
| `lib/core/` | Theme, motion, geometry helpers, `AppScope` (an `InheritedWidget` that hands the view-models to the tree) |

The trip planner (`lib/services/trip_planner.dart`) runs on the device:

- **Route samples:** every route path is resampled every 50 m.
- **Trip shapes:** direct trips, one transfer, and two transfers (only kept when faster than every trip with fewer jeeps).
- **Cost:** walk time × 1.3 detour at 1.2 m/s, plus ride time at 15 km/h, plus 5 min per transfer.
- **Wait side:** jeeps keep right, so the wait and para pins sit on the curb to the right of travel.

## Route data

`assets/data/routes.json` is generated. Don't edit it by hand.

- `tool/routes_seed.json`: the routes, their OpenStreetMap relation IDs and landmarks. **Edit this.**
- `tool/build_routes.py` (Python 3, standard library only) builds it:
  - **Route lines and stops:** fetched from OpenStreetMap through Overpass.
  - **Fallback lines:** routes without a usable relation are road-snapped with OSRM.
  - **Landmarks:** checked against Nominatim.
  - **Etiquette:** responses are cached in `tool/cache/` and requests are rate-limited.
- [docs/ROUTES.md](docs/ROUTES.md) is regenerated on every full build. It lists every direction with its length, landmarks and OpenStreetMap link.

```bash
python tool/build_routes.py discover      # list OSM route relations in Metro Cebu -> tool/osm_relations.csv
python tool/build_routes.py build         # full build -> assets/data/routes.json + docs/ROUTES.md
python tool/build_routes.py --help
```

Always run a full build before committing. `build --only CODE` writes a routes.json with only those routes.

**Older relations with gaps:** many older Cebu relations hold both directions in one unordered set of ways, with gaps. Set `"osm_graph": true` on those directions. The builder then:
- turns the ways into a small road network, respecting `forward`/`backward` roles;
- finds the path between the direction's `from` and `to` landmarks;
- road-snaps the gaps with OSRM. The build report lists every bridged gap.

**To fix a wrong route:**
- Best: fix the route relation on [openstreetmap.org](https://www.openstreetmap.org), then rebuild. That fixes it for every app that uses OpenStreetMap.
- Otherwise: point the route to a better relation, or adjust its landmarks, in `tool/routes_seed.json`.

Every route keeps `"verified": false` until someone checks it on the street.

**Route reviews:** every route has one GitHub issue titled `Route <CODE>: <name>` with the `route-review` label. The app reads its 👍/👎 reactions and comment count (Settings → Route reviews). After adding routes, run `python tool/route_issues.py` (needs `gh`, logged in) to create the missing issues. Use `--dry-run` first.

**Fares:** `assets/data/fares.json`. Raise its `revision` whenever the rates change.

**Places:** `tool/build_places.py` builds `assets/data/places.json`, the offline place search (about 24k places) from [Overture Maps Places](https://docs.overturemaps.org/guides/places/). Run `python tool/build_places.py --help` for the one-time download step.

## Online services and their rules

The app uses free servers with usage policies: OpenStreetMap tiles and Nominatim (OSMF), and walking paths on routing.openstreetmap.de (FOSSGIS). Their addresses come from [`config/services.json`](config/services.json). The app reads it from GitHub at most once a day, with a bundled copy in `assets/data/services.json` as the default.
- **To change a server or switch one off** (set it to `""`), edit `config/services.json` on `main`. The Nominatim policy requires this ability without an app update.
- **Keep:** an identifying User-Agent, at most 1 request per second, search only on submit (no autocomplete), no offline tile downloads, and visible attribution with a "fix the map" link.
- **Before any commercial use (e.g. ads):** move the build's road snapping off the OSRM demo server (non-commercial only), and expect to need paid or self-hosted maps if usage grows.

## Website

The project website (GitHub Pages, served from `docs/`) is generated from the app's data:

```bash
python tool/build_site.py                 # docs/index.html, docs/routes/*.html, docs/sitemap.xml, docs/llms.txt
flutter test tool/render_og_test.dart     # docs/assets/og.png, the link-preview image
```

Run `build_site.py` after every route data change, and commit `docs/` with the data. `docs/PRIVACY.md`, `TERMS.md` and `ROUTES.md` are rendered by GitHub Pages as they are. The site's look lives in `tool/site.css`.

## Logo and icons

`AppLogoPainter` (`lib/views/widgets/app_logo.dart`) is the single source of the logo. To regenerate the icons:

```bash
flutter test tool/render_logo_test.dart   # renders assets/brand/*.png and the notification icon
dart run flutter_launcher_icons            # Android and iOS launcher icons
git checkout ios/Runner.xcodeproj/project.pbxproj   # the icon tool also rewrites an unrelated iOS setting
```

## Releasing (and in-app updates)

Settings → **Check for updates** reads the latest GitHub release:

- **Newer data:** `routes.json` and `fares.json` attached to the release are used right away if their `revision` is higher than the app's. No reinstall needed.
- **Newer app:** if the release tag (`vX.Y.Z`) is newer than the app's version, the app offers to download the attached `.apk`.

**Signing:** release builds are signed with the key named in `android/key.properties` (git-ignored), which points to a keystore kept outside the repo. Android only installs an update signed with the same key as the installed app. If that keystore or its password is lost, existing users can't update; they would have to uninstall and reinstall. Keep a backup of both.

**To publish a release:**

1. Set `version:` in `pubspec.yaml` and `appVersion` in `lib/core/app_info.dart` to the same `X.Y.Z`. A test checks that they match.
2. `flutter build apk --release`
3. `cp build/app/outputs/flutter-apk/app-release.apk lugar-lang.apk`
4. `gh release create vX.Y.Z lugar-lang.apk assets/data/routes.json assets/data/fares.json --title "Lugar Lang X.Y.Z" --notes-file notes.md`

   Keep the APK name exactly `lugar-lang.apk`: the website and README download from `releases/latest/download/lugar-lang.apk`, which always serves the newest release's copy. The notes are shown in the app's update popup, so write them for riders (Markdown headings, `-` lists and `**bold**` are rendered).

**Data-only update** (new routes or fares, same app): rebuild the data, commit it, then replace the files on the latest release:

```bash
gh release upload vX.Y.Z assets/data/routes.json assets/data/fares.json --clobber
```

## Licenses

**Code:** [MIT](LICENSE).

**Data, map tiles and the bundled font** keep their own terms; see [NOTICE.md](NOTICE.md):
- OpenStreetMap data: ODbL
- Overture places: CDLA Permissive 2.0
- Plus Jakarta Sans font: SIL OFL 1.1
- Cebu Jeepneys reference: CC BY-NC 3.0. Because of this, treat the route data as non-commercial.
