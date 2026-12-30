// Uploads the stadiums in the app to CloudKit. Run it in Terminal from the project folder:
//
//   swift CloudKit/upload.swift check                  Checks the data. Needs no key or connection.
//   swift CloudKit/upload.swift setup development      Makes an upload key. Do this once for each environment.
//   swift CloudKit/upload.swift check-lock development Tries to add records, which must fail without the Admin role.
//   swift CloudKit/upload.swift upload development     Shows what would change, asks, then uploads.
//
// Use "production" in place of "development" for the live database.
// The private key is made on this Mac and kept in its keychain. It's never shown or written to a file.
// It's safe to run an upload again if it stops part-way.

import CryptoKit
import Foundation
import Security

let container = "iCloud.caseyhenderson.Stadiums"
let formatVersion = 1 // Must match `StadiumReleaseSummary.supportedFormat` in the app.
let resources = URL(filePath: "Stadiums/Resources")

typealias JSON = [String: Any]

struct Problem: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

// MARK: - The stadiums in the app

struct Place: Decodable, Equatable { let latitude, longitude: Double }

struct Ground: Decodable {
    let id: Int
    let name, club, clubID, category, city, county, imageName, wikiLink, credit, sourceURL: String
    let licenceURL: String?
    let coordinates: Place
    let isFeatured: Bool
    let photoVersion: Int

    var recordName: String { "stadium-\(id)" }
    var photo: URL { resources.appending(path: "\(imageName).jpg") }
    var photoSize: Int { (try? photo.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }

    /// Every field except the photo.
    var fields: [String: Any] {
        var fields: [String: Any] = [
            "stadiumID": id, "name": name, "club": club, "clubID": clubID, "category": category, "city": city,
            "county": county, "isFeatured": isFeatured ? 1 : 0, "isCurrent": 1, "wikiLink": wikiLink, "credit": credit,
            "sourceURL": sourceURL, "photoVersion": photoVersion,
            "location": ["latitude": coordinates.latitude, "longitude": coordinates.longitude],
        ]
        fields["licenceURL"] = licenceURL
        return fields
    }
}

struct DataFile: Decodable {
    let version: Int
    let stadiums: [Ground]
}

let leagues = ["International": 1, "Premier League": 20, "EFL Championship": 24, "EFL League One": 24, "EFL League Two": 24]

/// IDs of grounds that have left the app. People may have saved visits under them, so each can only be used again
/// by the same ground. Those with no club can never be used again.
let retiredIDs: [Int: (ground: String, clubID: String?)] = [
    1007: ("Brunton Park", "carlisle-united"), 1013: ("The New Lawn", "forest-green-rovers"), 1016: ("Holker Street", "barrow"),
    1018: ("Globe Arena", "morecambe"), 1047: ("Roots Hall", "southend-united"), 1094: ("Wetherby Road", "harrogate-town"),
    2001: ("Glanford Park", "scunthorpe-united"), 2003: ("Moss Rose Ground", nil), 2002: ("Kingsmeadow", nil),
    1020: ("Northampton's old ID", nil), 1054: ("Griffin Park", nil), 1078: ("Burnley's old ID", nil), 1081: ("Goodison Park", nil),
]

func loadStadiums() throws -> DataFile {
    let file = try JSONDecoder().decode(DataFile.self, from: Data(contentsOf: resources.appending(path: "stadiumData.json")))
    var problems: [String] = []
    if file.version < 1 { problems.append("The version must be 1 or more.") }
    for (field, values) in [("ID", file.stadiums.map { "\($0.id)" }), ("club ID", file.stadiums.map(\.clubID)),
                            ("name", file.stadiums.map(\.name))] {
        for (value, count) in Dictionary(grouping: values, by: \.self).mapValues(\.count) where count > 1 {
            problems.append("\(count) stadiums have the \(field) \(value).")
        }
    }
    let counts = Dictionary(grouping: file.stadiums, by: \.category).mapValues(\.count)
    for league in Set(leagues.keys).union(counts.keys).sorted() where counts[league] != leagues[league] {
        problems.append("\(league) has \(counts[league] ?? 0) stadiums, not \(leagues[league] ?? 0).")
    }
    for ground in file.stadiums {
        if let retired = retiredIDs[ground.id], retired.clubID != ground.clubID || retired.ground != ground.name {
            problems.append("\(ground.name) uses the ID \(ground.id), which is kept for \(retired.ground).")
        }
        if !(49.8...55.9).contains(ground.coordinates.latitude) || !(-5.8...1.8).contains(ground.coordinates.longitude) {
            problems.append("\(ground.name) isn't in England or Wales.")
        }
        if ground.photoVersion < 1 || ground.photoSize == 0 { problems.append("\(ground.name) has no photo or photo version.") }
        for link in [ground.wikiLink, ground.sourceURL, ground.licenceURL].compactMap(\.self)
        where URL(string: link)?.scheme != "https" {
            problems.append("\(ground.name) has a bad link: \(link)")
        }
        if ground.credit.contains("CC BY"), ground.licenceURL == nil { problems.append("\(ground.name) needs a licence link.") }
    }
    guard problems.isEmpty else { throw Problem(problems.joined(separator: "\n")) }
    return file
}

// MARK: - The keychain

struct Keychain {
    static let service = "Stadiums CloudKit upload"

    static func read(_ account: String) -> Data? {
        let query: JSON = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                           kSecAttrAccount as String: account, kSecReturnData as String: true]
        var result: CFTypeRef?
        return SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess ? result as? Data : nil
    }

    static func save(_ data: Data, as account: String) throws {
        let item: JSON = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                          kSecAttrAccount as String: account]
        SecItemDelete(item as CFDictionary)
        let status = SecItemAdd(item.merging([kSecValueData as String: data]) { $1 } as CFDictionary, nil)
        guard status == errSecSuccess else { throw Problem("Couldn't save to the keychain (error \(status)).") }
    }
}

func setUp(_ environment: String) throws {
    if Keychain.read("\(environment)-key-id") != nil {
        guard ask("There's already a key for \(environment). Type \"replace\" to make a new one:") == "replace" else { return }
    }
    let key = P256.Signing.PrivateKey()
    print("""

    1. In the CloudKit console, choose \(container), then \(environment.capitalized).
    2. Open Tokens & Keys, then add a server-to-server key.
    3. Paste in this public key. It isn't secret:

    \(key.publicKey.pemRepresentation)

    4. Save it, then copy the key ID it gives you.

    """)
    let id = ask("Key ID:")
    guard !id.isEmpty else { throw Problem("No key ID, so nothing was saved.") }
    try Keychain.save(key.rawRepresentation, as: "\(environment)-key")
    try Keychain.save(Data(id.utf8), as: "\(environment)-key-id")
    print("Saved to the keychain.")
}

func ask(_ question: String) -> String {
    print(question, terminator: " ")
    return readLine()?.trimmingCharacters(in: .whitespaces) ?? ""
}

// MARK: - CloudKit

/// Signs requests as Apple describes in "Authenticate Web Service Requests":
/// https://developer.apple.com/library/archive/documentation/DataManagement/Conceptual/CloudKitWebServicesReference/SettingUpWebServices.html
struct Database {
    let environment: String
    private let key: P256.Signing.PrivateKey
    private let keyID: String

    init(_ environment: String) throws {
        guard let key = Keychain.read("\(environment)-key"), let id = Keychain.read("\(environment)-key-id") else {
            throw Problem("There's no key for \(environment). Run: swift CloudKit/upload.swift setup \(environment)")
        }
        self.environment = environment
        self.key = try P256.Signing.PrivateKey(rawRepresentation: key)
        keyID = String(decoding: id, as: UTF8.self)
    }

    func send(_ action: String, _ content: JSON) async throws -> JSON {
        let path = "/database/1/\(container)/\(environment)/public/\(action)"
        let body = try JSONSerialization.data(withJSONObject: content)
        let date = Date.now.formatted(.iso8601)
        let message = "\(date):\(Data(SHA256.hash(data: body)).base64EncodedString()):\(path)"
        var request = URLRequest(url: URL(string: "https://api.apple-cloudkit.com\(path)")!)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(keyID, forHTTPHeaderField: "X-Apple-CloudKit-Request-KeyID")
        request.setValue(date, forHTTPHeaderField: "X-Apple-CloudKit-Request-ISO8601Date")
        request.setValue(try key.signature(for: Data(message.utf8)).derRepresentation.base64EncodedString(),
                         forHTTPHeaderField: "X-Apple-CloudKit-Request-SignatureV1")
        return try await Self.fetch(request)
    }

    static func fetch(_ request: URLRequest) async throws -> JSON {
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200, let answer = try JSONSerialization.jsonObject(with: data) as? JSON else {
            throw Problem("CloudKit answered \(status): \(String(decoding: data.prefix(500), as: UTF8.self))")
        }
        return answer
    }

    /// Every record of a type, including stadiums that have left.
    func records(ofType type: String) async throws -> [JSON] {
        var records: [JSON] = []
        var marker: Any?
        repeat {
            var content: JSON = ["query": ["recordType": type], "resultsLimit": 200]
            content["continuationMarker"] = marker
            let answer = try await send("records/query", content)
            records += try Self.checked(answer)
            marker = answer["continuationMarker"]
        } while marker != nil
        return records
    }

    func save(_ records: [JSON]) async throws {
        for batch in records.batches(of: 50) {
            let operations = batch.map { ["operationType": "forceUpdate", "record": $0] as JSON }
            _ = try Self.checked(try await send("records/modify", ["operations": operations]))
        }
    }

    /// Uploads one photo and returns the value for its field.
    func upload(photoFor ground: Ground) async throws -> JSON {
        let token: JSON = ["recordType": "Stadium", "recordName": ground.recordName, "fieldName": "photo"]
        let answer = try await send("assets/upload", ["tokens": [token]])
        guard let link = (answer["tokens"] as? [JSON])?.first?["url"] as? String,
              let url = URL(string: link, encodingInvalidCharacters: false) else {
            throw Problem("CloudKit gave no upload address for \(ground.name).")
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = try Data(contentsOf: ground.photo)
        // Without a type, this is sent as a web form and refused.
        request.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        request.setValue(Date.now.formatted(.iso8601), forHTTPHeaderField: "X-Apple-CloudKit-Request-ISO8601Date")
        do {
            guard let file = try await Self.fetch(request)["singleFile"] as? JSON else { throw Problem("There was no receipt.") }
            return file
        } catch {
            throw Problem("The photo of \(ground.name) wasn't accepted. \(error)")
        }
    }

    func delete(_ name: String, type: String) async throws {
        let record: JSON = ["recordType": type, "recordName": name]
        _ = try Self.checked(try await send("records/modify", ["operations": [["operationType": "forceDelete", "record": record]]]))
    }

    /// CloudKit reports a problem with one record inside an answer that otherwise succeeded.
    private static func checked(_ answer: JSON) throws -> [JSON] {
        let records = answer["records"] as? [JSON] ?? []
        for record in records {
            if let code = record["serverErrorCode"] {
                throw Problem("\(record["recordName"] ?? "A record"): \(code), \(record["reason"] ?? "no reason given")")
            }
        }
        return records
    }
}

extension Array {
    func batches(of size: Int) -> [[Element]] {
        stride(from: 0, to: count, by: size).map { Array(self[$0..<Swift.min($0 + size, count)]) }
    }
}

// MARK: - What has changed

struct Changes {
    var lines: [String] = []
    /// Fields to save for each record name.
    var fields: [String: JSON] = [:]
    var photos: [Ground] = []
}

func value(_ name: String, in record: JSON) -> Any? {
    ((record["fields"] as? JSON)?[name] as? JSON)?["value"]
}

func isSame(_ new: Any?, _ old: Any?) -> Bool {
    if let new = new as? [String: Double], let old = old as? JSON {
        return new.allSatisfy { key, number in abs(number - ((old[key] as? Double) ?? .infinity)) < 0.000001 }
    }
    return "\(new ?? "")" == "\(old ?? "")"
}

func changes(from records: [JSON], to stadiums: [Ground]) throws -> Changes {
    var changes = Changes()
    var problems: [String] = []
    let existing = Dictionary(records.map { ($0["recordName"] as? String ?? "", $0) }, uniquingKeysWith: { first, _ in first })
    for ground in stadiums {
        guard let old = existing[ground.recordName] else {
            changes.lines.append("New: \(ground.name) (\(ground.club)), ID \(ground.id)")
            changes.fields[ground.recordName] = ground.fields
            changes.photos.append(ground)
            continue
        }
        if !isSame(ground.clubID, value("clubID", in: old)) {
            problems.append("ID \(ground.id) belongs to \(value("name", in: old) ?? "another ground"). Give \(ground.name) a new one.")
            continue
        }
        let oldPhoto = value("photoVersion", in: old) as? Int ?? 0
        if ground.photoVersion < oldPhoto {
            problems.append("\(ground.name)'s photo version has gone down.")
        } else if ground.photoVersion > oldPhoto {
            changes.lines.append("Photo: \(ground.name)")
            changes.photos.append(ground)
        } else if let size = (value("photo", in: old) as? JSON)?["size"] as? Int, size != ground.photoSize {
            problems.append("\(ground.name)'s photo has changed, so raise its photo version.")
        }
        var changed: JSON = [:]
        for name in Set(ground.fields.keys).union(["licenceURL"]).sorted()
        where !isSame(ground.fields[name], value(name, in: old)) {
            changed[name] = ground.fields[name] ?? NSNull()
            changes.lines.append("\(ground.name): \(name) from \(value(name, in: old) ?? "nothing") to \(ground.fields[name] ?? "nothing")")
        }
        if !changed.isEmpty { changes.fields[ground.recordName] = changed }
    }
    let kept = Set(stadiums.map(\.recordName))
    for (name, record) in existing where !kept.contains(name) && value("isCurrent", in: record) as? Int == 1 {
        changes.lines.append("Leaving: \(value("name", in: record) ?? name). Its record is kept.")
        changes.fields[name] = ["isCurrent": 0]
    }
    guard problems.isEmpty else { throw Problem(problems.joined(separator: "\n")) }
    return changes
}

/// Values in the form CloudKit expects, with their types.
func record(_ name: String, type: String, fields: JSON) -> JSON {
    let typed = fields.mapValues { value -> JSON in
        switch value {
        case is String: ["value": value, "type": "STRING"]
        case is Int: ["value": value, "type": "INT64"]
        case is [String: Double]: ["value": value, "type": "LOCATION"]
        case is NSNull: ["value": value]
        default: ["value": value, "type": "ASSETID"]
        }
    }
    return ["recordType": type, "recordName": name, "fields": typed]
}

// MARK: - Uploading

func upload(to environment: String) async throws {
    let file = try loadStadiums()
    let database = try Database(environment)
    let release = try await database.records(ofType: "DataRelease").first
    let online = release.flatMap { value("version", in: $0) as? Int } ?? 0
    let changes = try changes(from: try await database.records(ofType: "Stadium"), to: file.stadiums)

    print("\n\(environment.capitalized) has version \(online). The app has version \(file.version).\n")
    if changes.lines.isEmpty && online == file.version { return print("Nothing has changed.") }
    guard file.version > online else {
        throw Problem((changes.lines + ["", "Raise the version in stadiumData.json above \(online), then try again."]).joined(separator: "\n"))
    }
    print(changes.lines.sorted().joined(separator: "\n"))
    print("\n\(changes.lines.count) changes, \(changes.photos.count) photos. Check each one: this reaches people without App Review.")
    guard ask("Type \"\(environment)\" to upload:") == environment else { return print("Nothing was uploaded.") }

    var fields = changes.fields
    for (index, ground) in changes.photos.enumerated() {
        print("Photo \(index + 1) of \(changes.photos.count): \(ground.name)")
        fields[ground.recordName, default: [:]]["photo"] = try await database.upload(photoFor: ground)
    }
    try await database.save(fields.sorted { $0.key < $1.key }.map { record($0.key, type: "Stadium", fields: $0.value) })

    // The release goes last, once everything else is there. New records can take a moment to appear.
    print("Checking...")
    for attempt in 1... {
        let left = try changesLeft(try await database.records(ofType: "Stadium"), file.stadiums)
        if left == 0 { break }
        guard attempt < 10 else { throw Problem("\(left) changes haven't appeared, so the release wasn't updated. Run this again.") }
        try await Task.sleep(for: .seconds(3))
    }
    try await database.save([record("current", type: "DataRelease", fields: [
        "version": file.version, "stadiumCount": file.stadiums.count, "formatVersion": formatVersion,
    ])])
    print("Done. \(environment.capitalized) now has version \(file.version).")
}

func changesLeft(_ records: [JSON], _ stadiums: [Ground]) throws -> Int {
    try changes(from: records, to: stadiums).lines.count
}

// MARK: - The lock

/// Run this without the Admin role. Anyone signed in to iCloud has the same access.
func checkLock(of environment: String) async throws {
    let database = try Database(environment)
    // The private ones come first, as nobody can add those here, not even with the Admin role.
    for type in ["Visit", "VisitPhoto", "WantToVisit", "Trip"] {
        do {
            try await database.save([record("lock-test", type: type, fields: [:])])
        } catch let problem as Problem where problem.description.contains("ACCESS_DENIED") {
            print("\(type): locked. \(problem)")
            continue
        }
        try await database.delete("lock-test", type: type)
        throw Problem("\(type) is NOT locked: a test record was added to the public database, then deleted. Fix this before going live.")
    }
    for (type, field) in [("Stadium", "isCurrent"), ("DataRelease", "version")] {
        do {
            try await database.save([record("lock-test", type: type, fields: [field: 0])])
        } catch let problem as Problem where problem.description.contains("ACCESS_DENIED") {
            print("\(type): locked. \(problem)")
            continue
        }
        try await database.delete("lock-test", type: type)
        throw Problem("\(type) is NOT locked: a test record was added, then deleted. If you have the Admin role, that's expected.")
    }
    print("\nThe lock works: this key can't add stadiums or releases without the Admin role, and can't add visits at all.")
}

// MARK: - Start

setvbuf(stdout, nil, _IONBF, 0)
let arguments = Array(CommandLine.arguments.dropFirst())
do {
    switch (arguments.first, arguments.dropFirst().first) {
    case ("check", nil):
        let file = try loadStadiums()
        print("Version \(file.version) is ready: \(file.stadiums.count) stadiums, no problems found.")
    case ("setup", let environment?) where ["development", "production"].contains(environment):
        try setUp(environment)
    case ("check-lock", let environment?) where ["development", "production"].contains(environment):
        try await checkLock(of: environment)
    case ("upload", let environment?) where ["development", "production"].contains(environment):
        try await upload(to: environment)
    default:
        print("Use: swift CloudKit/upload.swift check | setup development | check-lock development | upload development")
        exit(2)
    }
} catch {
    print("\nStopped:\n\(error)")
    exit(1)
}
