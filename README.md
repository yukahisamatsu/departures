# Departures

An iPhone and iPad home screen widget that shows the next two direct public transport
connections between two places you travel between, from whichever one you are closer to.

- Add pairs of places in the app (search, short name, optional nearby stop, optional line)
- Pairs are grouped by city; the top pair of the city you're in is what the widget shows
- Small and medium widgets; minutes count down between refreshes
- Pairs sync between your devices via iCloud key-value storage
- Your location stays on the device; only the registered places are sent to the routing API

## Data

Timetables and routing come from [Transitous](https://transitous.org)
([data sources](https://transitous.org/sources/)), which uses OpenStreetMap data
(© [OpenStreetMap contributors](https://www.openstreetmap.org/copyright)).
Requests send a `User-Agent` with the app name, version and a contact, as the
[Transitous usage policy](https://transitous.org/api/) asks.

## Build

Requires Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
xcodegen generate
open Departures.xcodeproj
```

The app icon is drawn by `swift tools/icon/main.swift <light|dark> <out.png>`.

Set your own `DEVELOPMENT_TEAM` in `project.yml`, and change the bundle IDs and the App Group
(`Public/targets.yml`, `Public/*.entitlements`, `PairStore.group` in `Shared/Pairs.swift`) to your own.

The source files contain `#if BUS22` blocks: they belong to the author's personal edition
and are not compiled in this build.

## License

MIT, see [LICENSE](LICENSE).
