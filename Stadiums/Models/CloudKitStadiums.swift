import CloudKit

/// Reads stadiums from the app's public CloudKit database. It never writes to it, and doesn't need an iCloud account.
struct CloudKitStadiums: StadiumSource {
    static let containerID = "iCloud.caseyhenderson.Stadiums"

    private var database: CKDatabase { CKContainer(identifier: Self.containerID).publicCloudDatabase }

    func latestRelease() async throws -> StadiumReleaseSummary {
        try StadiumReleaseSummary(record: try await database.record(for: CKRecord.ID(recordName: "current")))
    }

    func currentStadiums() async throws -> [Stadium] {
        let query = CKQuery(recordType: Stadium.recordType, predicate: NSPredicate(format: "isCurrent == 1"))
        // Everything except the photo, which is downloaded only when it's needed.
        let fields = Stadium.recordFields
        var page = try await database.records(matching: query, desiredKeys: fields)
        var results = page.matchResults
        while let next = page.queryCursor {
            page = try await database.records(continuingMatchFrom: next, desiredKeys: fields)
            results += page.matchResults
        }
        return try results.map { try Stadium(record: $0.1.get()) }
    }

    func photo(forStadium id: Int) async throws -> Data {
        let recordID = CKRecord.ID(recordName: Stadium.recordName(for: id))
        let result = try await database.records(for: [recordID], desiredKeys: ["photo"])[recordID]
        guard let file = (try result?.get()["photo"] as? CKAsset)?.fileURL else { throw UnreadableStadium() }
        return try Data(contentsOf: file)
    }
}

extension StadiumReleaseSummary {
    init(record: CKRecord) throws {
        guard let version = record["version"] as? Int,
              let stadiumCount = record["stadiumCount"] as? Int,
              let formatVersion = record["formatVersion"] as? Int else { throw UnreadableStadium() }
        self.init(version: version, stadiumCount: stadiumCount, formatVersion: formatVersion)
    }
}

extension Stadium {
    static let recordType = "Stadium"
    static let recordFields = ["stadiumID", "name", "club", "clubID", "category", "city", "county", "location", "isFeatured",
                               "wikiLink", "credit", "sourceURL", "licenceURL", "photoVersion"]

    static func recordName(for id: Int) -> String { "stadium-\(id)" }

    /// Throws if anything needed is missing, or the league is one this version doesn't know.
    init(record: CKRecord) throws {
        func field<Value>(_ name: String) throws -> Value {
            guard let value = record[name] as? Value else { throw UnreadableStadium() }
            return value
        }
        let id: Int = try field("stadiumID")
        guard record.recordID.recordName == Self.recordName(for: id),
              let category = Category(rawValue: try field("category")) else { throw UnreadableStadium() }
        let place: CLLocation = try field("location")
        let isFeatured: Int = try field("isFeatured")
        self.init(
            id: id,
            name: try field("name"),
            imageName: "", // Only for photos supplied with the app
            photoVersion: try field("photoVersion"),
            coordinates: Coordinates(latitude: place.coordinate.latitude, longitude: place.coordinate.longitude),
            county: try field("county"),
            city: try field("city"),
            club: try field("club"),
            clubID: try field("clubID"),
            category: category,
            isFeatured: isFeatured == 1,
            wikiLink: try field("wikiLink"),
            credit: try field("credit"),
            sourceURL: try field("sourceURL"),
            licenceURL: record["licenceURL"] as? String)
    }
}
