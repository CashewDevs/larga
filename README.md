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

## Route data pipeline

`tool/build_routes.py` (Python 3, standard library only) builds `assets/data/routes.json` from OpenStreetMap (Overpass), OSRM and Nominatim. See the script's `--help`.

## License

Code: [MIT](LICENSE). Data and map tiles: see [NOTICE.md](NOTICE.md) (OpenStreetMap ODbL, CARTO, CC BY-NC 3.0 sources).
