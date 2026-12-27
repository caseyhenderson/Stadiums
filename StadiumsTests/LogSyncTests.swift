import XCTest
@testable import Stadiums

/// The rules for combining two devices. Every test also checks that both devices reach the same answer.
class LogMergeTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func visit(_ note: String = "", edited: TimeInterval = 0) -> VisitCopy {
        VisitCopy(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, stadiumID: 1083, note: note,
                  created: start, changed: start + edited)
    }

    private func merge(_ a: VisitCopy, _ b: VisitCopy, line: UInt = #line) -> VisitCopy {
        XCTAssertEqual(a.merged(with: b), b.merged(with: a), "Both devices must agree", line: line)
        return a.merged(with: b)
    }

    func testTheLaterEditWinsAsAWhole() {
        var early = visit("Great pie", edited: 1)
        early.homeScore = 2
        let late = visit("Freezing", edited: 2)
        XCTAssertEqual(merge(early, late), late)
        XCTAssertNil(merge(early, late).homeScore, "Two edits are never mixed")
        XCTAssertEqual(merge(late, late), late)
    }

    func testDeletingRemovesTheVersionThatWasDeleted() {
        let saved = visit("Great pie", edited: 1)
        XCTAssertTrue(merge(saved, saved.deleted).isDeleted)
        XCTAssertTrue(merge(visit("Older"), saved.deleted).isDeleted)
        XCTAssertEqual(saved.deleted.note, "", "Nothing private is left behind")
    }

    func testAnEditTheDeletionDidNotKnowAboutWins() {
        let edited = visit("Edited on the iPad", edited: 5)
        XCTAssertEqual(merge(visit(edited: 1).deleted, edited), edited)
    }

    func testVersionsWithTheSameDateStillAgree() {
        let result = merge(visit("One"), visit("Two"))
        XCTAssertTrue(["One", "Two"].contains(result.note))
        var quick = visit()
        quick.isQuick = true
        XCTAssertEqual(merge(quick, visit("Details")).note, "Details")
    }

    func testThreeDevicesAgreeInAnyOrder() {
        let versions = [visit("One", edited: 1), visit("Two", edited: 2), visit(edited: 2).deleted, visit("Three", edited: 2)]
        let results = versions.permutations.map { order in order.dropFirst().reduce(order[0]) { $0.merged(with: $1) } }
        XCTAssertEqual(results.count, 24)
        XCTAssertTrue(results.allSatisfy { $0 == results[0] })
    }

    func testOnlySpareBlankVisitsAreRemoved() {
        func add(_ stadiumID: Int, after seconds: TimeInterval, quick: Bool = true, date: Date? = nil) -> VisitCopy {
            VisitCopy(id: UUID(), stadiumID: stadiumID, date: date, isQuick: quick, created: start + seconds, changed: start + seconds)
        }
        let older = add(1083, after: 0), newer = add(1083, after: 1)
        let detailed = add(1083, after: 2, quick: false), dated = add(1083, after: 3, date: start), elsewhere = add(1002, after: 4)
        let all = [newer, detailed, older, dated, elsewhere]
        XCTAssertEqual(all.spareBlanks, [newer])
        XCTAssertEqual(all.reversed().spareBlanks, [newer])
        XCTAssertEqual([older.deleted, newer].spareBlanks, [])
    }

    func testWantToVisitKeepsTheLatestChange() {
        let phone = WantToVisitList(stadiumIDs: [1, 2], changed: [1: start, 2: start, 3: start + 5])
        let pad = WantToVisitList(stadiumIDs: [3, 4], changed: [2: start + 1, 3: start, 4: start])
        let result = phone.merged(with: pad, visitsAdded: [:])
        XCTAssertEqual(result, pad.merged(with: phone, visitsAdded: [:]))
        XCTAssertEqual(result.stadiumIDs, [1, 4])
        XCTAssertEqual(result.merged(with: phone, visitsAdded: [:]), result, "Merging again changes nothing")
    }

    func testAVisitTakesAStadiumOffTheListUnlessItWasAddedAgain() {
        let list = WantToVisitList(stadiumIDs: [1, 2, 3], changed: [1: start, 2: start + 10])
        let visits: [Int: Date] = [1: start + 5, 2: start + 5, 3: start + 5]
        XCTAssertEqual(list.merged(with: WantToVisitList(), visitsAdded: visits).stadiumIDs, [2])
        XCTAssertEqual(WantToVisitList().merged(with: list, visitsAdded: visits).stadiumIDs, [2])
    }
}

private extension Array {
    var permutations: [[Element]] {
        guard count > 1 else { return [self] }
        return indices.flatMap { index in
            var rest = self
            let first = rest.remove(at: index)
            return rest.permutations.map { [first] + $0 }
        }
    }
}
