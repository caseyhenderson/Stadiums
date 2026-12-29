import UIKit
import XCTest
@testable import Stadiums

@MainActor
class VisitTicketTests: XCTestCase {
    /// Sunday 27 December 2026.
    private let today = DateComponents(calendar: .current, year: 2026, month: 12, day: 27, hour: 18).date!

    func testTeamsAndDateFromTheText() {
        for (lines, home, away, date) in [
            (["PREMIER LEAGUE", "LIVERPOOL v EVERTON", "Saturday 12 October 2024 KO 15:00", "BLOCK 104 ROW 12 SEAT 86"], "Liverpool", "Everton", day(2024, 10, 12)),
            (["Liverpool FC vs Man Utd", "Sun 5 Jan 25, 16:30"], "Liverpool", "Manchester United", day(2025, 1, 5)),
            (["LIVERPOOL", "V", "WOLVES", "12/10/2024 15:00"], "Liverpool", "Wolverhampton Wanderers", day(2024, 10, 12)),
            (["Liverpool v Real Madrid (Group stage)", "27.11.24"], "Liverpool", "Real Madrid", day(2024, 11, 27)),
            (["LIVERPOOL v BAYER LEVERKUSEN - Block 12"], "Liverpool", "Bayer Leverkusen", nil),
            (["Issued 01/09/2024", "Liverpool v Fulham", "Sat 14 Dec 2024"], "Liverpool", "Fulham", day(2024, 12, 14)),
            (["Liverpool v Fulham", "Sat 12 Oct"], "Liverpool", "Fulham", day(2024, 10, 12)),
            (["Liverpool v Fulham", "Anfield Road, Liverpool L4 0TH", "Next: Everton"], "Liverpool", "Fulham", nil),
            (["Everton v Liverpool"], "Liverpool", "Everton", nil),
            (["Arsenal v Chelsea", "OCT 12 2024"], "Arsenal", "Chelsea", day(2024, 10, 12)),
        ] as [([String], String, String, Date?)] {
            let ticket = matcher.ticketDetails(in: lines)
            XCTAssertEqual([ticket.homeTeam, ticket.awayTeam], [home, away], lines[0])
            XCTAssertEqual(ticket.date, date, lines.joined(separator: " | "))
        }
    }

    func testUncertainTicketsAreLeftEmpty() {
        for lines in [
            ["Taylor Swift", "Anfield Stadium", "ROW 12"],
            ["LIVERPOOL", "EVERTON", "FULHAM"],
            ["01/09/2024", "14/12/2024"],
            ["Liverpool v Liverpool"],
            ["Terms v conditions"],
            [],
        ] {
            XCTAssertEqual(matcher.ticketDetails(in: lines), TicketDetails(), lines.joined(separator: " | "))
        }
        XCTAssertNil(matcher.ticketDetails(in: ["Liverpool v Fulham", "3 January 2027"]).date, "The match hasn't happened yet")
    }

    func testOnlyEmptyFieldsAreFilled() {
        let ticket = TicketDetails(homeTeam: "Liverpool", awayTeam: "Everton", date: day(2024, 10, 12))
        let blank = VisitDetails(newVisitTo: anfield, on: today)
        let filled = matcher.fill(blank, suggestedDate: today, from: ticket)
        XCTAssertEqual(filled.awayTeam, "Everton")
        XCTAssertEqual(filled.date, day(2024, 10, 12))
        XCTAssertEqual([filled.note, filled.companions], ["", ""], "Nothing else is taken from a ticket")
        var typed = blank
        typed.awayTeam = "Fulham"
        typed.date = day(2020, 1, 1)
        XCTAssertEqual(matcher.fill(typed, suggestedDate: today, from: ticket), typed)
    }

    /// Reads made-up tickets with the real text recognition.
    func testReadingAPicture() async throws {
        let layouts: [([String], CGFloat)] = [
            (["PREMIER LEAGUE", "Liverpool v Everton", "Saturday 12 October 2024", "Kick-off 15:00", "Block 104  Row 12  Seat 86", "MR A SUPPORTER"], 0),
            (["LIVERPOOL FC", "V", "EVERTON FC", "SAT 12 OCT 2024 15:00", "ANFIELD ROAD STAND"], 0),
            (["Liverpool vs Everton", "12/10/2024", "ADULT £48.00", "Ref 7741-20931"], 0.06),
        ]
        for (text, angle) in layouts {
            let lines = try await TicketReader.lines(in: picture(of: text, turned: angle))
            XCTAssertEqual(matcher.ticketDetails(in: lines), TicketDetails(homeTeam: "Liverpool", awayTeam: "Everton", date: day(2024, 10, 12)),
                           lines.joined(separator: " | "))
        }
        do {
            _ = try await TicketReader.lines(in: Data("not a picture".utf8))
            XCTFail("That isn't a picture")
        } catch {}
    }

    private func picture(of lines: [String], turned angle: CGFloat) -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 900, height: 700)).jpegData(withCompressionQuality: 0.7) { context in
            UIColor(white: 0.93, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 900, height: 700))
            context.cgContext.rotate(by: angle)
            for (index, line) in lines.enumerated() {
                (line as NSString).draw(at: CGPoint(x: 70, y: 40 + index * 90), withAttributes: [.font: UIFont.systemFont(ofSize: 40, weight: .semibold)])
            }
        }
    }

    private let anfield = stadiumData.first { $0.id == 1083 }!

    private var matcher: VisitTextMatcher {
        VisitTextMatcher(clubs: Club.all(in: stadiumData), homeTeam: "Liverpool", favouriteTeam: "Liverpool", today: today)
    }

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        DateComponents(calendar: .current, year: year, month: month, day: day).date!
    }
}
