import Foundation
import Vision

/// What a ticket says about the match. Names, seats and barcodes are never looked for or kept.
struct TicketDetails: Equatable {
    var homeTeam = ""
    var awayTeam = ""
    var date: Date?
}

/// Reads the text in a picture, on this device. It needs no language model, so it works on every device.
enum TicketReader {
    /// Each line of text, from top to bottom. The picture isn't kept.
    nonisolated static func lines(in picture: Data) async throws -> [String] {
        // Turned the right way up, and small enough not to use a lot of memory.
        guard let image = VisitPhotoStore.resized(picture, to: 3000) else { throw CocoaError(.fileReadCorruptFile) }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["en-GB"]
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? [])
            .sorted { $0.boundingBox.maxY > $1.boundingBox.maxY }
            .compactMap { $0.topCandidates(1).first?.string }
    }
}

extension VisitTextMatcher {
    /// Finds two teams and a date. As with a description, anything uncertain is left empty.
    func ticketDetails(in lines: [String]) -> TicketDetails {
        // An address such as "Liverpool L4 0TH" names a city, not a team.
        let lines = lines.map(Self.simplified).filter { !Self.matches(#"(?i)\b[A-Z]{1,2}\d[A-Z\d]? ?\d[A-Z]{2}\b"#, in: $0) }
        var details = TicketDetails(date: ticketDate(in: lines))
        if let teams = lines.lazy.compactMap(teamsOnOneLine).first {
            (details.homeTeam, details.awayTeam) = teams
        } else {
            var teams: [String] = []
            for team in lines.flatMap(clubNames).map(teamName) where !teams.contains(team) { teams.append(team) }
            // Three or more could include a sponsor, a city or the next match.
            if teams.count == 2 { (details.homeTeam, details.awayTeam) = (teams[0], teams[1]) }
        }
        // The ground's own team is at home, however the ticket is laid out.
        if details.awayTeam == homeTeam { (details.homeTeam, details.awayTeam) = (details.awayTeam, details.homeTeam) }
        return details
    }

    /// Fills in what's empty, like `fill(_:suggestedDate:from:words:)`.
    func fill(_ details: VisitDetails, suggestedDate: Date?, from ticket: TicketDetails) -> VisitDetails {
        var filled = details
        if filled.awayTeam.isEmpty, !ticket.awayTeam.isEmpty, [homeTeam, ""].contains(filled.homeTeam) || filled.homeTeam == ticket.homeTeam {
            (filled.homeTeam, filled.awayTeam) = (ticket.homeTeam, ticket.awayTeam)
        }
        if filled.date == nil || filled.date == suggestedDate, let date = ticket.date { filled.date = date }
        return filled
    }

    /// "LIVERPOOL FC v REAL MADRID". One of them must be known, as other lines can have a "v" in too.
    private func teamsOnOneLine(_ line: String) -> (String, String)? {
        let name = #"([^\d,:;|]{2,40}?)"#
        guard let groups = Self.allMatches("(?i)^" + name + #" (?:v|vs|versus)\.? "# + name + #"(?: ?[-,:;|(\d].*)?$"#, in: line).first?.groups,
              let first = groups[0], let second = groups[1] else { return nil }
        let teams = [first, second].map { side -> (name: String, isKnown: Bool) in
            // "PREMIER LEAGUE LIVERPOOL" is still Liverpool.
            if let club = clubNames(in: side).last { return (teamName(club), true) }
            let name = teamName(side)
            return (name == name.uppercased() ? name.capitalized : name, false)
        }
        guard teams.contains(where: \.isKnown), teams[0].name != teams[1].name else { return nil }
        return (teams[0].name, teams[1].name)
    }

    /// The day of the match. If there are several, it's the one with a day of the week, as a date of sale rarely has one.
    private func ticketDate(in lines: [String]) -> Date? {
        let text = lines.joined(separator: "\n").lowercased()
        let weekday = #"(?:\b(sun|mon|tue|wed|thu|fri|sat)[a-z]*\.?,? (?:the )?)?"#
        let month = "(" + Self.months.map { String($0.prefix(3)) }.joined(separator: "|") + #")[a-z]*\.?"#
        let dayFirst = Self.allMatches(weekday + #"\b(\d{1,2})(?:st|nd|rd|th)?(?: of)?[ -]"# + month + #"(?:,?[ -]'?(\d{4}|\d{2})\b(?!:))?"#, in: text)
            .map { ($0.groups[0], $0.groups[1], $0.groups[2], $0.groups[3]) }
        let monthFirst = Self.allMatches(weekday + #"\b"# + month + #" (\d{1,2})(?:st|nd|rd|th)?\b(?!:)(?:,? (\d{4}))?"#, in: text)
            .map { ($0.groups[0], $0.groups[2], $0.groups[1], $0.groups[3]) }
        // These are British grounds, so the day comes first.
        let numbers = Self.allMatches(weekday + #"\b(\d{1,2})[/.-](\d{1,2})[/.-](\d{4}|\d{2})\b"#, in: text)
            .map { ($0.groups[0], $0.groups[1], $0.groups[2], $0.groups[3]) }

        var named: Set<Date> = [], others: Set<Date> = []
        for (weekday, day, month, year) in dayFirst + monthFirst + numbers {
            guard let day = day.flatMap({ Int($0) }), let month else { continue }
            guard let month = Int(month) ?? Self.months.firstIndex(where: { $0.hasPrefix(month) }).map({ $0 + 1 }) else { continue }
            let year = year.flatMap { Int($0) }.map { $0 < 100 ? $0 + 2000 : $0 }
            let weekday = weekday.flatMap { name in Self.weekdays.firstIndex { $0.hasPrefix(name) } }.map { $0 + 1 }
            guard let date = latest(day: day, month: month, year: year, weekday: weekday) else { continue }
            if weekday == nil { others.insert(date) } else { named.insert(date) }
        }
        let dates = named.isEmpty ? others : named
        return dates.count == 1 ? dates.first : nil
    }
}
