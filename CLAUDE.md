# Stadiums
SwiftUI app for tracking visits to football stadiums, with an Apple Watch companion.

If these notes disagree with the code, follow the code and say so.

## Check your work
```
xcodebuild build -project Stadiums.xcodeproj -scheme Stadiums -destination 'generic/platform=iOS Simulator' -derivedDataPath .build/dd
```
Then run the tests, using a simulator from `xcrun simctl list devices available`:
```
xcodebuild test -project Stadiums.xcodeproj -scheme Stadiums -destination 'id=<simulator ID>' -derivedDataPath .build/dd
```
The UI tests change the profile and permissions of the app they run on, so use a simulator. Check visible changes in the simulator.

The watch app has its own UI tests. Run them on a watch simulator with `-scheme WatchStadiums -only-testing:WatchStadiumsUITests`. Without the second part, the iPhone UI tests run too. The watch tests need a pair with no saved visits, as synced visits come back.

## Working here
- Refactor in small steps, and don't mix refactoring with new features.
- Branch from `main`, which is GitHub's default branch.

## Gotchas
- Every `imageName` in `stadiumData.json` needs a matching `.jpg` in both the iPhone and watch app targets. A missing one shows a grey square, and a test fails.
- Use traditional stadium names, not sponsor names, where there is one.
- The app says "visited", but the code still says `favourite`. Visits are saved in `UserDefaults` as stadium IDs under `favouriteStadiumIDs`, so don't rename that key. "Want to visit" is saved the same way under `wantToVisitStadiumIDs`. Never change a stadium's ID or give an old one to a different ground.
- A visited stadium can also be on "Want to visit", for a return trip. Marking or logging a visit takes it off.
- `VisitSync` keeps visits the same on the iPhone and watch. Each list has its own change dates, saved under `visitChangeDates` and `wantToVisitChangeDates`, and the latest change wins. Change them only through `UserData` or `VisitLog`, or the change won't be dated or sent.
- Test syncing on a 26.4 simulator pair or real devices. The 27.3 simulators don't start `appconduitd`, the system service that tells each device which apps the other has, so nothing syncs. With it started by hand, syncing works.
- `VisitLog` (iPhone and iPad only) saves each visit with SwiftData. `favouriteStadiumIDs` stays as the simple list for the watch, syncing and progress. New `Visit` properties must be optional or have a default. Keep `cloudKitDatabase: .none`: SwiftData's own syncing would clash with `CloudKitLog`, and deletes everything at sign-out. On the iPhone, mark visits through `VisitLog`, which updates the list too. The watch can't remove a visit with details: `detailedStadiumIDs` tells it which those are. The UI tests use a temporary log (`usesTemporaryVisitLog`). `VisitPhotoStore` shrinks each photo and removes its location before it's saved.
- `CloudKitLog` syncs the log through the user's own iCloud, using Apple's `CKSyncEngine`. It's off until the user turns it on. `LogSync` works out what to send and take in, `LogMerge` settles clashes, and both are tested without iCloud. Nothing that happens to an iCloud account may delete a visit from the device, and a different account is never sent anything until the user agrees.
- Delete visits only through `VisitLog`, so the other devices hear about it. A deleted visit stays in iCloud as an emptied record.
- To sync a new `Visit` property, add it to `VisitCopy`, to both directions in `CloudKitLog`'s `LogItem` extension, and to `CloudKit/schema.ckdb` as `ENCRYPTED`. Once live, a record type or field can never be changed or removed.
- iCloud syncing needs real devices with the same Apple Account: simulators don't get the push messages that start a sync. The UI tests never reach iCloud.
- `StadiumList` uses a small title on purpose. A large one slides over the pickers on iPad and watch, and they miss taps. Run the UI tests on an iPad simulator after changing that screen.
- Give `.searchable` the placement `.navigationBarDrawer(displayMode: .always)`. Otherwise an iPad hides the search field, because of the tabs.
- A map takes swipes itself. `StadiumDetail` limits its map to 40% of the height, so there's always room to scroll the page.
- IDs 1007, 1013, 1016, 1018, 1020, 1047, 1054, 1078, 1081, 1094 and 2001 to 2003 belong to grounds no longer in the data, and may be in people's saved favourites.
- Version 2.0 and earlier saved full copies of `Stadium` under `favourites`. `FavouritesStorage` converts them once. Keep that code, the old data and the `SavedFavourites` test fixture.
- The favourite club is saved as its `clubID`, so never change one. A club keeps its `clubID` when it moves ground. `FavouriteClubStorage` converts the short names saved by version 2.0 and earlier.
- A stadium with a missing field or unknown league is skipped, not shown. The tests catch this for the supplied data.
- Links inside a `NavigationStack` must pass a value (`NavigationLink(value:)`), not hold their own screen. Mixing the two stopped stadiums opening from the full list.
- `CountryMap` wraps UIKit's map on purpose. SwiftUI's draws every pin on top of the others and can't group them. The map ends where its key starts, so the key never covers a ground or Apple's "Legal" link. It moves by itself only when the league filter changes.
- `StadiumRepository` decides which stadiums the app uses: the last good download, or `stadiumData.json` if its `version` is higher. Raise `version` by one whenever that file changes, or people with a download won't see the change.
- Raise a stadium's `photoVersion` when its photo changes, as well as the file's `version`. `StadiumPhotos` uses a downloaded photo only if it's newer than the one in the app.
- A downloaded set is refused unless it's complete. In the supplied file, one bad stadium is skipped instead.
- iOS can only watch about 20 places at once. `StadiumAlerts` picks the nearest 20 on the "Want to visit" list, but cancelling must cover every stadium. When a ground leaves the data, add its ID to `departedIDs` there.
- `CloudKit/schema.ckdb` is the database layout and `CloudKit/upload.swift` uploads the data. Run `swift CloudKit/upload.swift check` after changing `stadiumData.json`. Only Casey runs uploads, and the key stays in the keychain.
- When a ground leaves the data, add its ID to `retiredIDs` in `CloudKit/upload.swift` too, as well as `departedIDs`.
