# AGENTS.md

MetroLog NYC is an iPhone and iPad app for tracking visited subway stations.
SwiftUI and SwiftData, iOS 17+, no third-party dependencies.

## Commands

```bash
scripts/test.sh             # Build and run the tests (under a minute)
scripts/test.sh --release   # Compile the optimized iPhone build
scripts/next-release.sh     # Print the next version, or nothing if none is due
scripts/check-mta.py        # Compare the stations with the MTA's current timetable
```

Pull requests must pass both `test.sh` commands. Tests run as a Mac app (Mac
Catalyst, Debug only), so they don't cover how the app looks on a phone.

Swift files and resources added under `MetroLogNYC/` or `MetroLogNYCTests/` are
picked up automatically. Don't list them in the project file.

## Commits and releases

- `main` only takes squash-merged pull requests, and commits must be signed.
- Merging never ships anything. The owner starts a release with
  `gh workflow run release.yml`, which uploads to TestFlight without asking
  again. Don't run it unless asked to.
- The version comes from commit messages since the last tag, and a squash merge
  uses the PR title. `feat:` is a minor version and `fix:`, `perf:` or `revert:`
  a patch. Other types, such as `refactor:` and `ci:`, don't call for a release,
  so use `fix:` for anything users should get.
- Don't edit the version in the project file. The release workflow sets it.

## Text and translations

- The app is in English and Spanish. New text needs a Spanish entry in
  `Localizable.xcstrings`. Building in Xcode adds new keys to it, but building
  from the command line doesn't, and the tests can't tell if one is missing.
- `Text("...")` is translated, but a plain `String` isn't, so use
  `String(localized:)`. Never show a `rawValue`: some are stored in the database.
- Don't translate station names or the MTA's line names. They match the signs.

## Protecting people's visits

The visits on someone's phone are the only copy, so treat stored data with care.

- `StationInfo.id` is the MTA's GTFS `stop_id`, and it's how a stored station is
  found again. Never change or reuse one.
- `StationData.sync` runs on every launch and updates stored stations from the
  bundled list. To correct a station, edit the list. Visited stations are never
  deleted, even if they're gone from the list.
- `Station.legacyIsVisited` and `legacyVisitedDate` hold visits from 1.2.7 and
  earlier. Keep them: people can update from any old version.
- Only make model changes SwiftData can migrate by itself, such as adding an
  optional property. There is no migration plan, and if the database can't be
  opened, people only see an error screen.
- Never delete or replace a database that fails to open.
- `UpgradeTests` opens a real database from 1.2.6 and checks that every visit
  survives. Never edit or regenerate its fixture. When a release ships a changed
  model, add a fixture from that version too.
- Change visits through `StationDisplayItem`, which saves right away. The one
  exception is `VisitBackup.restore`, which only ever adds visits.
- People keep backup files for years, so `VisitBackup` must keep reading old ones.
- Test runs keep their data in memory. Leave that check in `MetroLogNYCApp`:
  on a Mac the real path is shared with other apps.

## Where things are

- `Data/StationData.swift`: every station and complex, plus `sync`
- `Data/LineRouteData.swift`: the stops on each line in order, as station IDs. A
  station's `lines` and these routes must agree, and the tests check that they do.
- `Data/SubwayShapeData.swift`: loads the map lines from `Resources/subway_shapes.json`
- `Models/StationDisplayItem.swift`: one "stop" on screen, either a single
  station or a whole complex. Screens count and list these, not `Station`s.
- `Models/VisitBackup.swift`: the file people save their visits to
- `Services/LocationService.swift`: suggests nearby stops
- `Views/`: screens read the database directly with `@Query`; there are no view models

Lines follow the MTA's weekday daytime service, except that the N and Q also list
the local stops they make at other times. The F and M swap tunnels between Queens
and Manhattan at other times. A monthly workflow compares the stations with the
MTA's timetable and opens an issue if they differ.

`README.md` and `PRIVACY.md` are published as a website, and the App Store
listing depends on the privacy page. Keep both files where they are.
