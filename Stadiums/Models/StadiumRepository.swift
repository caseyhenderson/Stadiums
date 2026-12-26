import Foundation

/// Where the app gets its stadiums. Each app makes one of these and passes its stadiums on, so nothing else
/// needs to know where they came from.
@MainActor
final class StadiumRepository {
    let stadiums: [Stadium]

    init(bundled: [Stadium] = stadiumData) {
        stadiums = bundled
    }
}
