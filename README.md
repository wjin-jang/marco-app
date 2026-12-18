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
  DevTools              Location simulator, GPX replay, visit log (debug builds only)
BuildTools              Dev-only package that provides the SwiftLint binary
scripts                 lint.sh, format.sh, test.sh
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
- **Xcode GPX routes.** Run on the iOS Simulator or a device and pick a route from
  Debug › Simulate Location. This drives the real Core Location path.

## Catalogue

`Packages/MarcoKit/Sources/Catalogue/Resources/catalogue.json` ships in the app. Edit it with
**Marco Authoring** (it opens this checkout's file automatically): click the map to place a
collectible, drag the radius, write the description, preview it on a physics page, and save.
Validation runs on every change, in the tests and in CI.

Country outlines are rough hand-drawn placeholders for the UK and France until Natural Earth
boundaries are imported.

## CI

GitHub Actions on the `xcode-27` macOS runner: lint, module tests, and both app builds on every
pull request.
