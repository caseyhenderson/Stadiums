# Stadiums
SwiftUI app for tracking visits to football stadiums, with an Apple Watch companion.

If these notes disagree with the code, follow the code and say so.

## Check your work
```
xcodebuild build -project Stadiums.xcodeproj -scheme Stadiums -destination 'generic/platform=iOS Simulator' -derivedDataPath .build/dd
```
The tests are empty templates, so passing means nothing yet. Check visible changes in the simulator.

## Working here
- Refactor in small steps, and don't mix refactoring with new features.
- Branch from `Stadiums2023`. `master` is GitHub's default branch, but it is from 2020 and doesn't build.

## Gotchas
- Every `imageName` in `stadiumData.json` needs a matching `.jpg` in the app target. A missing one crashes the app when that image is shown.
- Favourites are saved in `UserDefaults` as full copies of `Stadium` and decoded with `try!`. Renaming or adding a required field, or removing a `Category` case, can crash the app for users with saved favourites. Migrate the old data first.
- Favourites are matched by stadium name, so renaming a stadium loses its favourite. Changing its league leaves the old one in the saved copy.
- `favourite` is the user's choice. `isFavorite` is a leftover field from the data file.
