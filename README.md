# Marco

A passport for your travels: Marco notices when you reach a landmark, city or border and drops a
handmade collectible into a full-screen 3D passport. The design doc is the source of truth for
product decisions.

**No AI-generated art or 3D models, ever.** Every collectible, stamp and illustration is
handmade by Woojin. Until one exists, the app shows a plain primitive (box, sphere, cylinder or
flat card) and typeset text.

## Layout

```
Marco.xcodeproj         iOS app (Marco) and Mac authoring app (Marco Authoring)
App/Marco               iOS app shell: wires the location engine to the passport
App/MarcoAuthoring      macOS tool for placing collectibles and writing the catalogue
App/GPX                 Routes for Xcode's Debug › Simulate Location
App/Config              Info.plist additions (background location)
Packages/MarcoKit       All app logic, one target per module:
  Catalogue             Collectible, city and country records; loading, nearest-place queries, validation
  LocationEngine        Border crossings, rolling geofences, visit confirmation, behind LocationSource
  PhotoScanner          Past and missed visits from photo location/date metadata only
  Collection            Visits → passport pages and awards; SwiftData models
  PassportUI            SwiftUI passport and the RealityKit physics page
  DevTools              Location simulator, trip recorder, visit log, physics playground (debug builds only)
BuildTools              Dev-only package that provides the SwiftLint binary
scripts                 lint.sh, format.sh, test.sh, import-boundaries.py, photo-fixtures.swift
```

Apple frameworks only: no third-party runtime dependencies. Swift 6 with strict concurrency,
iOS 27 and macOS 27, Xcode 27.

## Everyday commands

```bash
scripts/test.sh          # module tests, then build both apps
scripts/test.sh --unit   # module tests only
scripts/lint.sh          # swift-format + SwiftLint, same as CI
scripts/format.sh        # fix formatting in place
```

In Xcode, open `Marco.xcodeproj`. ⌘U on the Marco scheme runs the module tests.

## Travelling from your desk

- **Location simulator (in-app).** In a Debug build, tap the ladybug button → Trips and teleports.
  Play a scripted trip (e.g. Heathrow → Big Ben → Eurostar → Louvre, which crosses the UK/France
  border), teleport to any collectible, or replay a GPX file. The **Visit log** shows every event
  and why a visit did or didn't count. The simulator replaces Core Location behind the
  `LocationSource` protocol, so it exercises the same engine as a real trip.
- **Trip recorder (in-app).** Ladybug → Start recording, then go out. Every real location fix is
  saved, with its accuracy, until you stop. Recordings can be replayed through the simulator or
  shared as GPX for Xcode. The simulator's own fixes are never recorded.
- **Physics playground (in-app).** Ladybug → Physics playground. Drop any mix of collectibles (up to
  10 copies each, to judge crowding) and tune gravity, tilt, friction, bounce and how items slide
  in. Copy the values shown at the bottom of the settings into `PagePhysics.standard`.
- **Xcode GPX routes.** Run on the iOS Simulator or a device and pick a route from
  Debug › Simulate Location. This drives the real Core Location path.
- **Photo fixtures.** `Packages/MarcoKit/Tests/PhotoScannerTests/Fixtures/photo-fixtures.json`
  lists test photos with known places and dates; the backfill tests use it. To test the real
  PhotoKit path, boot a Simulator and run `scripts/photo-fixtures.swift`: it writes plain grey
  JPEGs carrying each fixture's location and date and adds them to the Simulator's Photos.

All dev tools are compiled only into Debug builds: every DevTools source file is wrapped in
`#if DEBUG`, so a Release build contains none of it.

## Catalogue

`Packages/MarcoKit/Sources/Catalogue/Resources/catalogue.json` ships in the app. Edit it with
**Marco Authoring** (it opens this checkout's file automatically): click the map to place a
collectible, drag the radius, write the description, preview it on a physics page, and save.
Validation runs on every change, in the tests and in CI.

Country outlines come from [Natural Earth](https://www.naturalearthdata.com) (public domain,
1:10m Admin 0 Countries) and live in `boundaries.json` beside the catalogue. When a country is
added, regenerate it with `scripts/import-boundaries.py` (instructions inside). Coastlines are
accurate to a few hundred metres, so the engine only counts a departure after 30 minutes outside
every known country, unless you arrive in another one first.

## Handmade art

Stamps, country illustrations and models are slots for Woojin's handmade files; until a file
exists, the app shows a plain placeholder (never generated art). Put files in
`Packages/MarcoKit/Sources/Catalogue/Resources/Art/` and name them on the country or collectible in
`catalogue.json` (`arrivalStampFile`, `departureStampFile`, `illustrationFile`, `usdzFile`).

- **Stamps:** transparent PNG at 3:2 (e.g. 600 × 400 px). Leave the middle clear: the app prints
  the date there. They are pressed into the page surface, so items roll over them.
- **Country illustration:** full-page PNG at the phone's shape (e.g. 1290 × 2796 px).

## CI

GitHub Actions on the `xcode-27` macOS runner: lint, module tests, and both app builds on every
pull request (to any branch) and on pushes to `main`.
