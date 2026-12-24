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
The UI tests change the profile and permissions of the app they run on, so use a simulator. The watch app's screens have no tests. Check visible changes in the simulator.

## Working here
- Refactor in small steps, and don't mix refactoring with new features.
- Branch from `Stadiums2023`. `master` is GitHub's default branch, but it is from 2020 and doesn't build.

## Gotchas
- Every `imageName` in `stadiumData.json` needs a matching `.jpg` in both the iPhone app and watch extension targets. A missing one shows a grey square, and a test fails.
- Favourites mean "visited". They are saved in `UserDefaults` as stadium IDs under `favouriteStadiumIDs`. Never change a stadium's ID or give an old one to a different ground.
- IDs 1013, 1020, 1021, 1044, 1047, 1078 and 2001 to 2003 belong to grounds no longer in the data, and may be in people's saved favourites.
- Version 2.0 and earlier saved full copies of `Stadium` under `favourites`. `FavouritesStorage` converts them once. Keep that code, the old data and the `SavedFavourites` test fixture.
- `favourite` and `isFavorite` in `Stadium` are leftovers from the data file. Use `UserData.isFavourite`.
- Club names in `Club` are saved, so renaming or removing one resets that user's club to Arsenal.
- iOS can only watch about 20 places at once. `StadiumAlerts`, in `SchedulerButton.swift`, picks the nearest 20.
