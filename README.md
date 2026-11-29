<img src="assets/brand/logo.svg" alt="Larga logo" width="96">

# Larga — Cebu Jeepney Route & Trip Planner

An open-source, offline-first Flutter app for riding jeepneys in Metro Cebu:

- Browse jeepney routes by code (e.g. `04L`, `13C`): the route line on a map, both directions, and landmarks along the way.
- See your current location.
- Plan a trip: walk → jeep → (optional transfer) → walk, including which side of the road to wait on, which code to ride, where to *para* (get off), and the estimated fare.

No accounts. Route data is bundled with the app.

> ⚠️ Route data is community-derived and **unverified** until checked on the street. Fares are estimates; the fare guide inside the jeep takes precedence.

## Build

```bash
flutter pub get
flutter run
```

Design review without a phone: `flutter test tool/screenshots_test.dart` renders the main screens (light and dark) to `build/screenshots/`.

## Route data pipeline

`tool/build_routes.py` (Python 3, standard library only) builds `assets/data/routes.json` from OpenStreetMap (Overpass), OSRM and Nominatim. See the script's `--help`.

`tool/build_places.py` builds `assets/data/places.json`, the offline place search (about 24k Metro Cebu places from [Overture Maps Places](https://docs.overturemaps.org/guides/places/), free and open, no API key). Run `python tool/build_places.py --help` for the download step.

[docs/ROUTES.md](docs/ROUTES.md) lists every route direction with its length, landmarks and a link to the OpenStreetMap relation it comes from, for checking routes one by one.

Every build stamps a higher `revision`; for `assets/data/fares.json`, raise `revision` by hand whenever the rates change.

## Releasing (and in-app updates)

Settings → **Check for updates** reads the latest GitHub release of this repository:

- `routes.json` / `fares.json` attached to the release are downloaded and used immediately if their `revision` is higher than the app's (no reinstall needed).
- If the release tag (`vX.Y.Z`) is newer than the app's version, the app offers to download the attached `.apk`.

To publish a release:

1. Set `version:` in `pubspec.yaml` and `appVersion` in `lib/core/app_info.dart` to the same `X.Y.Z` (a test checks they match).
2. `flutter build apk --release`
3. `cp build/app/outputs/flutter-apk/app-release.apk larga-X.Y.Z.apk`
4. `gh release create vX.Y.Z larga-X.Y.Z.apk assets/data/routes.json assets/data/fares.json --title "Larga X.Y.Z" --notes "What changed"`

Data-only update (new routes or fares, same app): rebuild the data, commit it, then replace the files on the latest release:
`gh release upload vX.Y.Z assets/data/routes.json assets/data/fares.json --clobber`

## License

Code: [MIT](LICENSE). Data and map tiles: see [NOTICE.md](NOTICE.md) (OpenStreetMap ODbL, CC BY-NC 3.0 sources).
