# Data & third-party notices

The **source code** of Lugar Lang is MIT-licensed (see `LICENSE`). The **data and map tiles** it uses are not covered by the MIT license and keep their own terms:

- **Route geometry** derived from OpenStreetMap: © OpenStreetMap contributors, available under the [Open Database License (ODbL)](https://opendatacommons.org/licenses/odbl/). `assets/data/routes.json` is a derived database and is likewise made available under the ODbL.
- **Map tiles**: © OpenStreetMap contributors, served by the [OpenStreetMap Foundation tile servers](https://operations.osmfoundation.org/policies/tiles/) (dark mode is a colour filter applied on the device).
- **Road snapping** (build time only, by `tool/build_routes.py`) via the public [OSRM](https://project-osrm.org/) demo server, whose use is limited to non-commercial purposes; switch the build to another router before any commercial use. **Geocoding checks** via [Nominatim](https://nominatim.org/) (OpenStreetMap data, ODbL).
- **Walking paths** (shown when online) come from OSRM's foot profile on [routing.openstreetmap.de](https://routing.openstreetmap.de/about.html), run by FOSSGIS e.V., using OpenStreetMap data (ODbL).
- **Place search** (`assets/data/places.json`, offline) comes from [Overture Maps Places](https://docs.overturemaps.org/guides/places/) by the Overture Maps Foundation, under the [Community Data License Agreement – Permissive 2.0](https://cdla.dev/permissive-2-0/). Records from Foursquare are under [Apache 2.0](https://www.apache.org/licenses/LICENSE-2.0) and from AllThePlaces under CC0. Sources include Meta, Microsoft, Foursquare and AllThePlaces. Built by `tool/build_places.py`. The licence texts ship with the data: [`assets/licenses/CDLA-Permissive-2.0.txt`](assets/licenses/CDLA-Permissive-2.0.txt) and [`assets/licenses/Apache-2.0.txt`](assets/licenses/Apache-2.0.txt); the app also shows them under Settings → Open-source licenses.
- **Font**: [Plus Jakarta Sans](https://github.com/tokotype/PlusJakartaSans) by Tokotype, under the [SIL Open Font License 1.1](assets/fonts/OFL.txt), bundled in `assets/fonts/`.
- [Cebu Jeepneys](https://cebujeepneys.weebly.com) by John Mercado Lee was consulted as a reference while choosing which routes to add. No content from it is copied into Lugar Lang's data or app: every route line comes from OpenStreetMap, road snapping, news reports or rider reports (see each route's `sources` in `assets/data/routes.json`).
- Route **42E** (Mango Jeep, Talisay – IT Park, modern jeep) is not on OpenStreetMap: its line is road-snapped with OSRM through the places listed in a news report (The Freeman, "Modern jeeps to play Talisay-IT Park route", 13 Dec 2021). Only the list of places was used.
- Route **NAGA-IT** (Naga – IT Park, modern jeep): the route's existence is from news reports of its special permit (Philstar, 2 Feb 2023); its streets after Bulacao come from a rider. Its real code is unconfirmed ("NAGA-IT" is a stand-in), and its line is road-snapped with OSRM.
- Route **MING-IT** (Minglanilla – IT Park, modern jeep): reported by a rider; its streets are assumed to match NAGA-IT from Minglanilla on, and its real code is unconfirmed.
- Other public Cebu jeepney guides were used only as a reference for stop order; no content was copied from them.
- **No affiliation:** Lugar Lang is independent and not affiliated with the LTFRB, DOTr, any jeepney operator or cooperative (including brands such as Mango Jeep), or any business named in the app. Names are used only to describe routes and places; trademarks belong to their owners.

Privacy: see [docs/PRIVACY.md](docs/PRIVACY.md). Terms: see [docs/TERMS.md](docs/TERMS.md).

Every route is marked **unverified** until it has been checked on the street. Fares are estimates; the fare guide posted inside the jeepney takes precedence.
