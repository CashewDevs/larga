# Data & third-party notices

The **source code** of Larga is MIT-licensed (see `LICENSE`). The **data and map tiles** it uses are not covered by the MIT license and keep their own terms:

- **Route geometry** derived from OpenStreetMap: © OpenStreetMap contributors, available under the [Open Database License (ODbL)](https://opendatacommons.org/licenses/odbl/). `assets/data/routes.json` is a derived database and is likewise made available under the ODbL.
- **Map tiles**: © OpenStreetMap contributors, served by the [OpenStreetMap Foundation tile servers](https://operations.osmfoundation.org/policies/tiles/) (dark mode is a colour filter applied on the device).
- **Road snapping** via the public [OSRM](https://project-osrm.org/) demo server; **geocoding checks** via [Nominatim](https://nominatim.org/) (OpenStreetMap data, ODbL).
- **Walking paths** (shown when online) come from OSRM's foot profile on [routing.openstreetmap.de](https://routing.openstreetmap.de/about.html), run by FOSSGIS e.V., using OpenStreetMap data (ODbL).
- **Place search** (`assets/data/places.json`, offline) comes from [Overture Maps Places](https://docs.overturemaps.org/guides/places/) by the Overture Maps Foundation, under the [Community Data License Agreement – Permissive 2.0](https://cdla.dev/permissive-2-0/). Records from Foursquare are under [Apache 2.0](https://www.apache.org/licenses/LICENSE-2.0) and from AllThePlaces under CC0. Sources include Meta, Microsoft, Foursquare and AllThePlaces. Built by `tool/build_places.py`.
- **Font**: [Plus Jakarta Sans](https://github.com/tokotype/PlusJakartaSans) by Tokotype, under the [SIL Open Font License 1.1](assets/fonts/OFL.txt), bundled in `assets/fonts/`.
- Some route descriptions were cross-checked against [cebujeepneys.weebly.com](https://cebujeepneys.weebly.com) by John Mercado Lee, licensed [CC BY-NC 3.0](https://creativecommons.org/licenses/by-nc/3.0/). Because of this, the bundled route data should be treated as **non-commercial**.
- Route **42E** (Mango Jeep, Talisay – IT Park, modern jeep) is not on OpenStreetMap: its line is road-snapped with OSRM through the places listed in a news report (The Freeman, "Modern jeeps to play Talisay-IT Park route", 13 Dec 2021). Only the list of places was used.
- Route **NAGA-IT** (Naga – IT Park, modern jeep): the route's existence is from news reports of its special permit (Philstar, 2 Feb 2023); its streets after Bulacao come from a rider. Its real code is unconfirmed ("NAGA-IT" is a stand-in), and its line is road-snapped with OSRM.
- Route **MING-IT** (Minglanilla – IT Park, modern jeep): reported by a rider; its streets are assumed to match NAGA-IT from Minglanilla on, and its real code is unconfirmed.
- Other public Cebu jeepney guides were used only as a reference for stop order; no content was copied from them.

Every route is marked **unverified** until it has been checked on the street. Fares are estimates; the fare guide posted inside the jeepney takes precedence.
