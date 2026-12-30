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

### Accessibility
The app aims beyond WCAG 2.2 AA, and these checks hold it there:
- `scripts/check-accessibility.sh quick` runs SwiftLint's two accessibility rules and `ContrastTests`. With `git config core.hooksPath .githooks`, it runs before each push.
- `scripts/check-accessibility.sh iphone` and `ipad` run `AccessibilityTests`: Apple's audit of every main screen in light mode, dark mode and the largest text, plus a search for buttons that share a name.
- GitHub runs all three on every pull request.

Add each new screen to `AccessibilityTests`, and each new colour pair to `ContrastTests`. The first lists the problems from before the checks existed. Remove those as they're fixed, and never add to them. The checks can't replace trying VoiceOver and Voice Control by hand.

The app's colours are in `Palette.swift`. Use `Color.quiet` instead of `.secondary`, `Color.pitch` instead of `Color.accentColor`, and `Color.pitchFill` behind white words.

## Working here
- Refactor in small steps, and don't mix refactoring with new features.
- Branch from `main`, which is GitHub's default branch.

## Gotchas
- Every `imageName` in `stadiumData.json` needs a matching `.jpg` in both the iPhone and watch app targets. A missing one shows a grey square, and a test fails.
- `Resources/LargePhotos` holds larger copies of 71 photos, for the ground page on iPhone and iPad only. They use the same names and credits. When a ground's photo changes, change or remove its larger copy too.
- Use traditional stadium names, not sponsor names, where there is one.
- The app says "visited", but the code still says `favourite`. Visits are saved in `UserDefaults` as stadium IDs under `favouriteStadiumIDs`, so don't rename that key. "Want to visit" is saved the same way under `wantToVisitStadiumIDs`. Never change a stadium's ID or give an old one to a different ground.
- A visited stadium can also be on "Want to visit", for a return trip. Marking or logging a visit takes it off.
- `VisitSync` keeps visits the same on the iPhone and watch. Each list has its own change dates, saved under `visitChangeDates` and `wantToVisitChangeDates`, and the latest change wins. Change them only through `UserData` or `VisitLog`, or the change won't be dated or sent.
- Test syncing on a 26.4 simulator pair or real devices. The 27.3 simulators don't start `appconduitd`, the system service that tells each device which apps the other has, so nothing syncs. With it started by hand, syncing works.
- `VisitLog` (iPhone and iPad only) saves each visit with SwiftData. `favouriteStadiumIDs` stays as the simple list for the watch, syncing and progress. New `Visit` properties must be optional or have a default. Keep `cloudKitDatabase: .none`: SwiftData's own syncing would clash with `CloudKitLog`, and deletes everything at sign-out. On the iPhone, mark visits through `VisitLog`, which updates the list too. The watch can't remove a visit with details: `detailedStadiumIDs` tells it which those are. The UI tests use a temporary log (`usesTemporaryVisitLog`). `VisitPhotoStore` shrinks each photo and removes its location before it's saved.
- `CloudKitLog` syncs the log through the user's own iCloud, using Apple's `CKSyncEngine`. It's off until the user turns it on. `LogSync` works out what to send and take in, `LogMerge` settles clashes, and both are tested without iCloud. Nothing that happens to an iCloud account may delete a visit from the device, and a different account is never sent anything until the user agrees.
- Delete visits only through `VisitLog`, so the other devices hear about it. A deleted visit stays in iCloud as an emptied record.
- Optional details of a visit, such as kick-off and seat, are in `VisitExtras`. Choices are saved as codes. Never rename a code, and keep any the app doesn't know, as a later version may have written it. `Vote` holds friends' names, so keep votes out of widgets and shared pictures.
- To sync a new `Visit` property, add it to `VisitCopy` or `VisitExtras`, to both directions in `CloudKitLog`, and to `CloudKit/schema.ckdb` as `ENCRYPTED`. A test compares the fields sent with that file. `Trip` is in the layout but not in the app yet. Once live, a record type or field can never be changed or removed.
- iCloud syncing needs real devices with the same Apple Account: simulators don't get the push messages that start a sync. The UI tests never reach iCloud.
- Everything must work without AI, and AI stays on the device. `VisitReader` uses Apple's model if the device has it and the person hasn't turned it off in Settings. Otherwise, or if the model fails or refuses, `VisitTextMatcher.pickedWords` finds the names. The UI tests run without the model unless they pass `reader: "pretend"`.
- In "Describe your day", the model or `pickedWords` only picks out names. `VisitTextMatcher` decides the teams, score, date and note in ordinary code, drops anything the person didn't write, and leaves anything uncertain empty. Keep it that way: a wrong score is worse than none.
- `VisitReaderTests` runs 95 descriptions with and without the real model, in about a minute and a half. Run it after changing `VisitReader`, `VisitTextMatcher` or the iOS version. The model's part is skipped where there's no working model, such as the 26.5 simulator. To check a change fairly, add new descriptions instead of fitting the rules to these.
- `MatchResults` looks up a ground and day in `results.csv.zlib`, and the visit form asks before filling anything in. `scripts/make-results.py` makes the file from openfootball's `england` collection, and corrects known mistakes and matches played away from a club's usual ground. When a club moves ground, add the old one there. Check new results against another source first: 2025–26 had many wrong kick-offs, and openfootball's other collection had wrong scores.
- `TicketReader` reads tickets with Vision, not a language model, so it works on every device. Take only the teams and date from a ticket, and never keep the picture or its text: tickets show names, seats and barcodes.
- `CheckIn` logs visits from outside the app's screens: the "Log Visit" button on an arrival alert, Siri and Shortcuts (`LogVisitIntent`). Alert buttons must work in the background, never open the app: tapped on a watch, one that opens the app would open the watch app instead. Set up anything they need in `StadiumsApp.init`, as no screen may exist.
- The iPad app also runs on Macs ("Designed for iPad"). Macs can't send location alerts, so `StadiumAlerts.isAvailable` hides the setting there. A Mac window can stay open for days, so `Refresher` checks for changes there every 15 minutes. The UI tests pretend with `-pretendMac YES`.
- Run `testArrivingAtAStadiumSendsAnAlertThatLogsTheVisit` on an iOS 26.5 simulator, and skip it on others.
- Widgets can't see the app's saved data. `WidgetUpdater` writes a small copy (`WidgetSnapshot`) to the App Group folder and refreshes them. The visits themselves stay where they are, so don't move them there. The iPhone and watch have separate folders. When the iPhone sends visits, the system opens the watch app in the background and suspends it when `.backgroundTask(.watchConnectivity)` ends, so save everything before then.
- Never put notes, people or photos in `WidgetSnapshot`. "On this day" stays off the Lock Screen and StandBy (`containerBackgroundRemovable(false)`).
- `StadiumsWidgets` (iPhone and iPad) and `WatchStadiumsWidgets` share the code in `StadiumsWidgets/`. Changing a widget's `kind` removes it from people's screens.
- "Find past visits" checks every photo's place itself, because Photos can't search by place. `PastVisitFinder` holds the rules. It reads only dates and places, never changes the library, and asks for access only when someone taps the button.
- The UI tests use made-up photos (`-pretendPhotos`). Those have no pictures, so check small pictures and the access question with real photos: `xcrun simctl addmedia` keeps the location saved in a JPEG.
- The away-day planner (`AwayDay`) works without a connection for towns and grounds in the data. `PlaceSearch` sends what's typed to Apple Maps, so call it only when someone taps Search, never as they type. The planner never asks for location. The UI tests cover only the offline part.
- `Achievements` works badges out from `VisitLog` and saves the earned ones under `earnedBadges`, by ID, so never change a badge's ID. A badge stays when a league, a ground or the home town changes, and goes only when someone removes the visits that earned it. No streaks and no notifications about badges.
- `UserData.home` is the home town, or the chosen club's ground. It's nil until someone chooses, because the Arsenal they see before that is only a default. The home town stays on the device and out of shared pictures.
- `SeasonRecap` counts only what was recorded. A visit with no date is in no season, and a ground with one isn't called new. The shared picture must never include notes, companions, club badges or league logos, and has a photo only if the person picks one.
- `WelcomeView` appears once, only for someone with no club, visits or list, and asks for no permissions. The UI tests skip it unless they pass `isNew: true`.
- Every setting is in `SettingsView`, opened from the gear on the profile, and saves as it changes. Each starts as the app behaved before the choice existed. Distances are always worked out in miles: `DistanceUnit` only changes how they're shown, so never save or compare its text. Text size, dark mode, contrast and motion follow the device, so don't add switches for them.
- Add touch feedback with `feel(_:from:trigger:)`, which follows the choice in Settings.
- `StadiumList` uses a small title on purpose. A large one slides over the pickers on iPad and watch, and they miss taps. Run the UI tests on an iPad simulator after changing that screen.
- Give `.searchable` the placement `.navigationBarDrawer(displayMode: .always)`. Otherwise an iPad hides the search field, because of the tabs.
- A map takes swipes itself, so the one in `StadiumDetail` is only a picture. "Directions" opens Apple Maps.
- In `Stand`, every ground keeps the same seat, in alphabetical order by league. Never sort visited grounds first.
- IDs 1007, 1013, 1016, 1018, 1020, 1047, 1054, 1078, 1081, 1094 and 2001 to 2003 belong to grounds no longer in the data, and may be in people's saved favourites.
- Version 2.0 and earlier saved full copies of `Stadium` under `favourites`. `FavouritesStorage` converts them once. Keep that code, the old data and the `SavedFavourites` test fixture.
- The favourite club is saved as its `clubID`, so never change one. A club keeps its `clubID` when it moves ground. `FavouriteClubStorage` converts the short names saved by version 2.0 and earlier.
- A stadium with a missing field or unknown league is skipped, not shown. The tests catch this for the supplied data.
- Links inside a `NavigationStack` must pass a value (`NavigationLink(value:)`), not hold their own screen. Mixing the two stopped stadiums opening from the full list.
- `CountryMap` wraps UIKit's map on purpose. SwiftUI's draws every pin on top of the others and can't group them. The filters sit above the map and the chosen ground's card sits beneath it, so neither covers a ground or Apple's "Legal" link. It moves by itself only for a new league, or when the card would hide the chosen pin.
- `StadiumRepository` decides which stadiums the app uses: the last good download, or `stadiumData.json` if its `version` is higher. Raise `version` by one whenever that file changes, or people with a download won't see the change.
- Raise a stadium's `photoVersion` when its photo changes, as well as the file's `version`. `StadiumPhotos` uses a downloaded photo only if it's newer than the one in the app.
- A downloaded set is refused unless it's complete. In the supplied file, one bad stadium is skipped instead.
- iOS can only watch about 20 places at once. `StadiumAlerts` picks the nearest 20 on the "Want to visit" list, but cancelling must cover every stadium. When a ground leaves the data, add its ID to `departedIDs` there.
- `CloudKit/schema.ckdb` is the database layout and `CloudKit/upload.swift` uploads the data. Run `swift CloudKit/upload.swift check` after changing `stadiumData.json`. Only Casey runs uploads, and the key stays in the keychain.
- When a ground leaves the data, add its ID to `retiredIDs` in `CloudKit/upload.swift` too, as well as `departedIDs`.
