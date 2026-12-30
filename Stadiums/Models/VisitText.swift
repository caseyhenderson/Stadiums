import Foundation

/// The parts of someone's description of their day, copied from what they wrote.
struct PickedWords: Equatable, Sendable {
    var teams: [String] = []
    var companions: [String] = []
}

/// Turns a description, such as "Beat Everton 2–1 with Dad", into details for the visit form.
///
/// The language model only picks out words. Everything that could be wrong in a way that matters is decided here: which
/// club a name means, the score, who won and the date. Anything uncertain is left empty.
struct VisitTextMatcher {
    var clubs: [Club]
    /// The team that usually plays at this ground.
    var homeTeam: String
    /// Who "we" are, if they're playing.
    var favouriteTeam: String?
    var today = Date.now
    var calendar = Calendar.current

    /// Fills in what's empty. The date and home team a new form suggests can be replaced too, as nobody typed them.
    func fill(_ details: VisitDetails, suggestedDate: Date?, from text: String, words: PickedWords) -> VisitDetails {
        var filled = details
        let text = Self.simplified(text)
        let names = words.teams.map(Self.teamOnly).filter {
            Self.contains($0, in: text) && !Self.notTeams.contains($0.lowercased()) && !isOnlyAPlace($0, in: text)
                && !Self.matches(#"\d\s*-\s*\d|[.,!?]$"#, in: $0)
        }
        let people = words.companions.map(Self.simplified).filter {
            Self.contains($0, in: text) && !Self.pronouns.contains($0.lowercased())
        }

        fillTeams(&filled, names: names)
        if filled.homeScore == nil, filled.awayScore == nil, !filled.homeTeam.isEmpty, !filled.awayTeam.isEmpty,
           let score = score(in: text, home: filled.homeTeam, away: filled.awayTeam, names: names) {
            (filled.homeScore, filled.awayScore) = score
        }
        if filled.date == nil || filled.date == suggestedDate, let date = date(in: text, names: names) { filled.date = date }
        if filled.companions.isEmpty { filled.companions = people.formatted(.list(type: .and)) }
        if filled.note.isEmpty { filled.note = note(from: text, filled: filled, names: names, people: people) }
        return filled
    }

    // MARK: - Teams

    private func fillTeams(_ filled: inout VisitDetails, names: [String]) {
        guard filled.awayTeam.isEmpty else { return }
        var teams: [String] = []
        for team in names.map(teamName) where !teams.contains(team) { teams.append(team) }
        var others = teams.filter { $0 != filled.homeTeam }
        // Alone, "Liverpool Legends" at Anfield is the home side. A name that isn't a club, such as "Pre-season
        // friendly" or a friend's, is ignored if a club is named too.
        if others.count == 1, others[0].hasPrefix(filled.homeTeam + " ") { others = [] }
        if others.count == 2, isClub(homeTeam), !others[0].hasPrefix(homeTeam), !others.allSatisfy(isClub) {
            others = others.filter(isClub)
        }
        if others.count == 1 {
            // A club doesn't play a national team, so one club at Wembley means the other wasn't mentioned.
            let isClubAtNationalGround = !isClub(homeTeam) && filled.homeTeam == homeTeam && isClub(others[0])
            if !isClubAtNationalGround { filled.awayTeam = others[0] }
        } else if others.count == 2, teams.count == 2, filled.homeTeam == homeTeam {
            // Neither is the usual home team, as at a cup final.
            (filled.homeTeam, filled.awayTeam) = (others[0], others[1])
        }
    }

    /// The model sometimes takes the verb too: "Beat Man U".
    private static func teamOnly(_ name: String) -> String {
        simplified(name).replacingOccurrences(of: #"(?i)^(beat|beating|beaten|lost to|saw|watched) "#, with: "", options: .regularExpression)
    }

    /// "The train from Derby" doesn't mean Derby County.
    private func isOnlyAPlace(_ name: String, in text: String) -> Bool {
        let name = NSRegularExpression.escapedPattern(for: name.lowercased())
        return !Self.matches(#"(?<!\bfrom |\bvia |\bnear |\bthrough )(?<!\w)"# + name + #"(?!\w)"#, in: text.lowercased())
    }

    private func isClub(_ name: String) -> Bool { clubs.contains { $0.name == name } }

    /// The app's name for a team. A team it doesn't know stays as it was written.
    func teamName(_ written: String) -> String {
        var name = written.lowercased().trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        if name == homeTeam.lowercased() { return homeTeam }
        for start in ["the "] where name.hasPrefix(start) { name = String(name.dropFirst(start.count)) }
        for ending in [" fc", " f.c", " afc", " a.f.c"] where name.hasSuffix(ending) { name = String(name.dropLast(ending.count)) }
        name = name.replacingOccurrences(of: " utd", with: " united")
        if let club = clubs.first(where: { $0.name.lowercased() == name }) { return club.name }
        if let id = Self.nicknames[name], let club = clubs.first(where: { $0.id == id }) { return club.name }
        // "Huddersfield" can only be Huddersfield Town, but "Sheffield" could be either club.
        let matches = clubs.filter { $0.name.lowercased().hasPrefix(name + " ") }
        return matches.count == 1 ? matches[0].name : written
    }

    /// Only names that mean one club. "Magpies" and "Hatters" are left out, as they're shared.
    private static let nicknames = [
        "gunners": "arsenal", "villa": "aston-villa", "bournemouth": "afc-bournemouth", "cherries": "afc-bournemouth",
        "brighton and hove albion": "brighton-and-hove-albion", "seagulls": "brighton-and-hove-albion",
        "palace": "crystal-palace", "toffees": "everton", "cottagers": "fulham", "tigers": "hull-city",
        "tractor boys": "ipswich-town", "man city": "manchester-city", "man u": "manchester-united",
        "man united": "manchester-united", "toon": "newcastle-united", "forest": "nottingham-forest",
        "notts forest": "nottingham-forest", "black cats": "sunderland", "spurs": "tottenham-hotspur",
        "clarets": "burnley", "rams": "derby-county", "boro": "middlesbrough", "canaries": "norwich-city",
        "pompey": "portsmouth", "qpr": "queens-park-rangers", "blades": "sheffield-united",
        "sheff united": "sheffield-united", "saints": "southampton", "potters": "stoke-city", "swans": "swansea-city",
        "hornets": "watford", "west brom": "west-bromwich-albion", "wba": "west-bromwich-albion",
        "baggies": "west-bromwich-albion", "hammers": "west-ham-united", "wolves": "wolverhampton-wanderers",
        "wimbledon": "afc-wimbledon", "tykes": "barnsley", "terriers": "huddersfield-town", "foxes": "leicester-city",
        "orient": "leyton-orient", "mk dons": "milton-keynes-dons", "posh": "peterborough-united",
        "argyle": "plymouth-argyle", "owls": "sheffield-wednesday", "sheff wed": "sheffield-wednesday",
        "sheff wednesday": "sheffield-wednesday", "latics": "wigan-athletic", "stanley": "accrington-stanley",
        "crewe": "crewe-alexandra", "mariners": "grimsby-town", "vale": "port-vale",
    ]

    // MARK: - Finding names without a language model

    /// Picks out the words a language model would, using the app's clubs and common phrases. It misses more names than
    /// the model does, such as a team that isn't in the app, unless it follows a word like "against".
    func pickedWords(in text: String) -> PickedWords {
        let text = Self.simplified(text)
        var teams = clubNames(in: text).filter { !isOnlyAPlace($0, in: text) }
        // Two other clubs might only be mentioned in passing, unless the text says they played each other.
        let others = Set(teams.map(teamName)).subtracting([homeTeam])
        if isClub(homeTeam), others.count > 1 {
            let isPair = zip(teams, teams.dropFirst()).contains { first, second in
                let pair = [first, second].map(NSRegularExpression.escapedPattern(for:))
                return Self.matches("(?i)" + pair[0] + #",? (?:v|vs|versus|against|beat|lost to|drew with|\d{1,2}-\d{1,2}),? "# + pair[1], in: text)
            }
            if !isPair || others.count > 2 { teams = [] }
        }
        if teams.allSatisfy({ teamName($0) == homeTeam }) {
            // A capital letter is the only sign that an unknown name is one.
            let name = #"((?:[A-Z][\w'&.]*)(?: (?:[A-Z][\w'&]*)){0,3})"#
            let home = "(?i:" + NSRegularExpression.escapedPattern(for: homeTeam) + ")"
            let patterns = [
                #"\b(?i:v|vs|versus|against|beat|lost to|beaten by|friendly with|drew with) "# + name, #"(?i:\b(?:lost|won|drew|beaten) \S+ (?:to|against|with|by)) "# + name,
                home + #" \d{1,2}-\d{1,2} "# + name, name + #" \d{1,2}-\d{1,2} "# + home, home + #" \d{1,2} "# + name + #" \d{1,2}\b"#,
            ]
            let days = Set((Self.weekdays + Self.months).map(\.capitalized))
            teams += patterns.flatMap { Self.allMatches($0, in: text) }.compactMap { $0.groups[0] }
                .filter { !days.contains($0) && teamName($0) != homeTeam }.prefix(1)
        }
        return PickedWords(teams: teams, companions: people(in: text).filter { person in !teams.contains { $0.contains(person) } })
    }

    /// Every mention of a club, as it was written.
    func clubNames(in text: String) -> [String] {
        var names = Set(clubs.map { $0.name.lowercased() } + [homeTeam.lowercased()])
        names.formUnion(Self.nicknames.keys)
        names.formUnion(names.filter { $0.hasSuffix(" united") }.map { $0.replacingOccurrences(of: " united", with: " utd") })
        for club in clubs {
            let words = club.name.lowercased().split(separator: " ")
            // "Huddersfield" is enough for Huddersfield Town, as no other club starts with it.
            for count in 1..<max(words.count, 1) {
                let start = words.prefix(count).joined(separator: " ")
                if clubs.filter({ $0.name.lowercased().hasPrefix(start + " ") }).count == 1 { names.insert(start) }
            }
        }
        names.subtract(["port", "queens", "crystal", ""])
        let list = names.sorted { $0.count > $1.count }.map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
        let side = #"(?: (?:women|ladies|legends|u\d\ds?|under[ -]\d\ds?))?"#
        return Self.allMatches(#"(?i)(?<!\w)((?:"# + list + ")" + side + #")(?!\w)(?! (?:services|station|airport|road|day)\b)"#, in: text)
            .compactMap { $0.groups[0] }
            .filter { !($0.lowercased() == "derby" && Self.matches(#"(?i)\bderby (game|match)\b"#, in: text)) }
            // "Went reading" and "a walk in the forest" aren't clubs.
            .filter { $0.first?.isUppercase == true || !Self.everydayWords.contains($0.lowercased()) }
    }

    private static let everydayWords: Set<String> = [
        "reading", "derby", "forest", "palace", "villa", "vale", "orient", "stanley", "saints", "tigers", "foxes", "rams",
        "swans", "owls", "hammers", "blades", "wolves", "potters", "posh", "mariners", "hornets", "canaries", "eagles",
        "seagulls", "cherries", "toffees", "terriers", "stoke", "crewe", "swindon", "bury",
    ]

    /// People after "with" or "took": a name, or a word such as "Dad".
    private func people(in text: String) -> [String] {
        let relation = "(?i:dad|daddy|mum|mam|mom|parents|brothers?|sisters?|sons?|daughters?|wife|husband|partner|fiancée?|girlfriend|boyfriend|mates?|friends?|lads|girls|boys|kids|family|grandad|grandpa|grandma|nan|gran|uncle|aunt|auntie|aunty|cousins?|nephew|niece|papa)"
        let person = #"(?:(?i:my|our|the) )?(?:"# + relation + #"(?: [A-Z][\w'-]*)?|[A-Z][\w'-]*(?: [A-Z][\w'-]*)?)"#
        let list = "(" + person + "(?:(?:, | and | & |, and )" + person + ")*)"
        return Self.allMatches(#"(?<!\bfriendly |\bFriendly |\bdrew |\bDrew |\bdraw )\b(?i:with|took|brought|me and) "# + list + #"(?!\w)"#, in: text).compactMap { $0.groups[0] }
            .flatMap { $0.replacingOccurrences(of: ", and | and | & ", with: ", ", options: .regularExpression).components(separatedBy: ", ") }
            .map { $0.replacingOccurrences(of: "^(?i:my|our) ", with: "", options: .regularExpression) }
            .filter { clubNames(in: $0).isEmpty }
    }

    // MARK: - Score

    private static let numbers = ["nil", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]

    private func score(in text: String, home: String, away: String, names: [String]) -> (Int, Int)? {
        let marked = marked(text, home: home, away: away, names: names)
        guard !Self.matches(#"\b(last (season|year|time)|previous)\b"#, in: marked) else { return nil }

        // A score is two numbers, followed by something that can come after a score. "2-3 pints" isn't one.
        let number = #"(\d{1,2}|"# + Self.numbers.joined(separator: "|") + ")"
        let next = #"(?=\s*(?:$|[,.!?;)]|HOMETEAM|AWAYTEAM|(?:and|but|with|by|at|in|on|to|against|over|v|vs|away|home|last|yesterday|today|win|victory|defeat|loss|draw|thanks|after|then|so|for|despite|under|in front)\b))"#
        let notFinal = #"(?!\s*(?:at (?:half|the break)|on (?:pens|penalties|agg)|after extra|in the first))"#
        let pattern = #"(?<![\w/.:£$-])"# + number + #"(?:\s*-\s*|\s+)"# + "(?:" + number + "|(all))" + #"(?![\w/:%-])"# + notFinal + next
        var found: [(first: Int, second: Int, range: Range<String.Index>)] = []
        for match in Self.allMatches(pattern, in: marked) {
            guard let first = value(match.groups[0]),
                  let second = match.groups[2] == nil ? value(match.groups[1]) : first else { continue }
            let before = marked[..<match.range.lowerBound].suffix(30), after = marked[match.range.upperBound...].prefix(25)
            let isSomethingElse = Self.matches(#"\b(rows?|seats?|block|section|gate|aged?|ages|(should|could|would)( have|'ve)( been)?|from)\W*$"#, in: String(before))
                || Self.matches(#"half[ -]?time|\bpens\b|penalt|aggregate|shoot-?out"#, in: before + " " + after)
            if !isSomethingElse { found.append((first, second, match.range)) }
        }
        // "Liverpool 4 Everton 0"
        for match in Self.allMatches("(HOMETEAM|AWAYTEAM) " + number + ",? (HOMETEAM|AWAYTEAM) " + number + #"(?![\w/:%-])(?=\s*(?:$|[,.!?;)]))"#, in: marked) {
            guard found.isEmpty, match.groups[0] != match.groups[2],
                  let first = value(match.groups[1]), let second = value(match.groups[3]) else { return nil }
            return match.groups[0] == "HOMETEAM" ? (first, second) : (second, first)
        }
        // Two different scores could be half time and full time, so don't guess.
        guard let score = found.first, found.allSatisfy({ ($0.first, $0.second) == (score.first, score.second) }) else { return nil }
        if score.first == score.second { return (score.first, score.second) }

        let sentence = marked.replacingCharacters(in: score.range, with: "SCORE")
        let winners = winners(in: sentence, home: home, away: away)
        guard winners.count <= 1 else { return nil }
        let (high, low) = (max(score.first, score.second), min(score.first, score.second))
        // "Everton 2-1 Fulham" gives each team its own score.
        let ordered = Self.allMatches(#"(HOMETEAM|AWAYTEAM),? SCORE,? (HOMETEAM|AWAYTEAM)"#, in: sentence)
            + Self.allMatches(#"(HOMETEAM|AWAYTEAM) (?:v|vs|versus)\.? (HOMETEAM|AWAYTEAM)[,:]? SCORE"#, in: sentence)
        if let teams = ordered.first?.groups, teams[0] != teams[1] {
            let isHomeFirst = teams[0] == "HOMETEAM"
            let result = isHomeFirst ? (score.first, score.second) : (score.second, score.first)
            if let winner = winners.first, (winner == .home) != (result.0 > result.1) { return nil }
            return result
        }
        return switch winners.first {
        case .home: (high, low)
        case .away: (low, high)
        case nil: nil
        }
    }

    private func value(_ text: String?) -> Int? {
        guard let text else { return nil }
        return Int(text) ?? Self.numbers.firstIndex(of: text)
    }

    private enum Side { case home, away }

    /// Everyone the text says won. More than one means it isn't clear.
    private func winners(in sentence: String, home: String, away: String) -> Set<Side> {
        let team = "(HOMETEAM|AWAYTEAM)"
        // "Should have won" isn't a win.
        let really = ["should have ", "should've ", "could have ", "nearly ", "almost ", "never ", "didn't ", "not ", "deserved to "]
            .map { "(?<!\($0))" }.joined()
        let subject = #"(?<!\bat )(?<!\bv )(?<!\bvs )(?<!\bagainst )(?<!\bto )(?<!\bwith )(?<!\bby )(?<!\bbeat )"# + team + #"(?: \w+)? "#
        let won = [
            really + #"\b(?:lost|losing|beaten|hammered|thrashed|battered|stuffed|defeated|defeat)(?: SCORE)?(?: \w+)? (?:to|by|against)(?: \w+)? "# + team,
            subject + really + #"(?:won|win|winning)\b(?! (?:a|an|the)\b)"#,
        ]
        let lost = [
            really + #"\b(?:beat|beating|defeat|defeated|thrash|thrashed|hammer|hammered|smash|smashed|batter|battered|stuffed|edge|edged)(?! by)(?: \w+){0,2}? "# + team,
            really + #"\b(?:won|win|winning|victory)(?: SCORE)?(?: \w+)? (?:against|over|at|v|vs) "# + team,
            subject + really + #"(?:lost|losing|lose)\b(?! (?:a|an|the)\b)"#,
        ]
        func sides(_ patterns: [String]) -> [Side] {
            patterns.flatMap { Self.allMatches($0, in: sentence) }.map { $0.groups[0] == "HOMETEAM" ? .home : .away }
        }
        var winners = Set(sides(won))
        winners.formUnion(sides(lost).map { $0 == .home ? .away : .home })

        // "We won" only means something if the favourite club was playing.
        let we: Side? = favouriteTeam == home ? .home : favouriteTeam == away ? .away : nil
        if let we {
            let start = #"(?:^|[.!?] |\bwe )"#
            if Self.matches(start + really + #"(?:won\b(?! (?:a|an|the)\b)|beat (?:them|SCORE))"#, in: sentence) { winners.insert(we) }
            if Self.matches(start + really + #"(?:lost|got beaten|were beaten)\b(?! (?:a|an|the)\b)"#, in: sentence) {
                winners.insert(we == .home ? .away : .home)
            }
        }
        return winners
    }

    /// Lower case, with each mention of a team replaced by which side it's on.
    private func marked(_ text: String, home: String, away: String, names: [String]) -> String {
        var marked = text.lowercased()
        var aliases: [(name: String, side: String)] = []
        for (team, side) in [(home, "HOMETEAM"), (away, "AWAYTEAM")] {
            let id = clubs.first { $0.name == team }?.id
            let nicknames = Self.nicknames.filter { $0.value == id }.map(\.key)
            aliases += (names.filter { teamName($0) == team } + nicknames + [team]).map { ($0.lowercased(), side) }
        }
        for alias in aliases.sorted(by: { $0.name.count > $1.name.count }) {
            let pattern = #"\b(?:the )?"# + NSRegularExpression.escapedPattern(for: alias.name) + #"(?:'s)?\b"#
            marked = marked.replacingOccurrences(of: pattern, with: alias.side, options: .regularExpression)
        }
        return marked
    }

    // MARK: - Note

    /// The person's own words, without the parts that only say what's now in the other fields. A part with anything more
    /// to it is kept whole, so nothing they wrote is lost.
    private func note(from text: String, filled: VisitDetails, names: [String], people: [String]) -> String {
        let teams = names.filter { [filled.homeTeam, filled.awayTeam].contains(teamName($0)) }
        var used = (teams + [filled.homeTeam, filled.awayTeam].filter { !$0.isEmpty } + people.filter { filled.companions.contains($0) }).map(NSRegularExpression.escapedPattern(for:))
        if filled.homeScore != nil { used += [#"\d{1,2}\s*-\s*\d{1,2}"#, #"\b\d{1,2}\b"#] + Self.numbers.map { #"\b"# + $0 + #"\b"# } + [#"\b(all|beat|won|win|lost|drew|draw)\b"#] }
        if let date = date(in: text, names: names), date == filled.date {
            used += Self.months + Self.weekdays + [#"boxing day"#, "last night", "yesterday", "today", "tonight", #"\b\d{1,2}(st|nd|rd|th)?\b"#, #"\b\d{4}\b"#]
        }
        used = used.sorted { $0.count > $1.count }
            + [#"\b(a|an|and|the|we|i|it|was|were|my|our|on|in|of|at|to|by|with|went|go|see|saw|watched|v|vs|versus|against|over|last|home|away)\b"#]
        let kept = Self.allMatches(#".+?(?:[.,!?;]+(?=\s|$)\s*|$)"#, in: text).map { String(text[$0.range]) }.filter { part in
            let rest = part.replacingOccurrences(of: "(?i)(" + used.joined(separator: "|") + ")", with: "", options: .regularExpression)
            return rest.contains { $0.isLetter || $0.isNumber }
        }
        // A part that now follows a full stop starts a sentence.
        let sentences = kept.reduce("") { text, part in
            let startsSentence = text.isEmpty || Self.matches(#"[.!?]\s*$"#, in: text)
            return text + (startsSentence ? part.prefix(1).uppercased() + part.dropFirst() : part)
        }
        return sentences.trimmingCharacters(in: .whitespacesAndNewlines.union(.init(charactersIn: ",;")))
    }

    // MARK: - Date

    static let months = ["january", "february", "march", "april", "may", "june", "july", "august", "september",
                                 "october", "november", "december"]
    static let weekdays = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]

    /// Nil unless the text gives exactly one day, today or earlier.
    private func date(in text: String, names: [String]) -> Date? {
        var text = text.lowercased()
        // Sheffield Wednesday isn't a day.
        for name in names { text = text.replacingOccurrences(of: name.lowercased(), with: "") }
        text = text.replacingOccurrences(of: #"\b(sheffield|sheff) wednesday\b"#, with: "", options: .regularExpression)
        let today = calendar.startOfDay(for: today)
        func daysAgo(_ days: Int) -> Date? { calendar.date(byAdding: .day, value: -days, to: today) }
        var dates: Set<Date> = []

        if Self.matches(#"\b(today|tonight|this (morning|afternoon|evening))\b"#, in: text) { dates.insert(today) }
        if Self.matches(#"\b(yesterday|last night)\b"#, in: text), let day = daysAgo(1) { dates.insert(day) }
        for match in Self.allMatches(#"\b(\d{1,2}|a|one|two|three|four|five|six) (day|week)s? ago\b"#, in: text) {
            guard let word = match.groups[0], let count = word == "a" ? 1 : value(word) else { continue }
            if let day = daysAgo(match.groups[1] == "week" ? count * 7 : count) { dates.insert(day) }
        }
        let weekday = #"(?<!good )(?<!next )(?<!every )(?<!black )\b(last )?("# + Self.weekdays.joined(separator: "|") + #")\b(?! (?:week|after|before)\b)"#
        for match in Self.allMatches(weekday, in: text) {
            guard let name = match.groups[1], let index = Self.weekdays.firstIndex(of: name) else { continue }
            var days = (calendar.component(.weekday, from: today) - (index + 1) + 7) % 7
            if days == 0, match.groups[0] != nil { days = 7 }
            if let day = daysAgo(days) { dates.insert(day) }
        }
        let month = "(" + Self.months.joined(separator: "|") + ")"
        let dayFirst = Self.allMatches(#"\b(\d{1,2})(?:st|nd|rd|th)?(?: of)? "# + month + #"\b(?:,? (\d{4}))?"#, in: text)
        let monthFirst = Self.allMatches(#"\b"# + month + #" (\d{1,2})(?:st|nd|rd|th)?\b(?:,? (\d{4}))?"#, in: text)
        for (day, month, year) in dayFirst.map({ ($0.groups[0], $0.groups[1], $0.groups[2]) })
            + monthFirst.map({ ($0.groups[1], $0.groups[0], $0.groups[2]) }) {
            guard let day = day.flatMap({ Int($0) }), let index = month.flatMap(Self.months.firstIndex(of:)) else { continue }
            if let date = latest(day: day, month: index + 1, year: year.flatMap { Int($0) }) { dates.insert(date) }
        }
        for match in Self.allMatches(#"\bboxing day\b(?: (\d{4}))?"#, in: text) {
            if let date = latest(day: 26, month: 12, year: match.groups[0].flatMap { Int($0) }) { dates.insert(date) }
        }
        guard dates.count == 1, let date = dates.first, date <= today else { return nil }
        return date
    }

    /// Without a year, the last time that day came round.
    ///
    /// A day of the week shows which year it was, so older years are tried too: 12 October was last a Saturday in 2024.
    func latest(day: Int, month: Int, year: Int?, weekday: Int? = nil) -> Date? {
        let thisYear = calendar.component(.year, from: today)
        let givenYear = year
        for year in year.map({ [$0] }) ?? (0...(weekday == nil ? 1 : 11)).map({ thisYear - $0 }) {
            let parts = DateComponents(year: year, month: month, day: day)
            guard let date = calendar.date(from: parts), calendar.component(.day, from: date) == day else { continue }
            // With a year printed, the day of the week adds nothing.
            let isRightDay = weekday == nil || parts.year == givenYear || calendar.component(.weekday, from: date) == weekday
            if date <= today, isRightDay { return date }
        }
        return nil
    }

    // MARK: - Helpers

    private static let pronouns: Set<String> = ["we", "us", "them", "they", "i", "me", "you", "he", "she", "him", "her", "everyone", "nobody"]
    /// Colours are shared by many clubs, and often mean "us".
    private static let notTeams = pronouns.union(["reds", "the reds", "blues", "the blues", "whites", "the whites",
                                                 "beat", "beaten", "won", "lost", "drew", "cup"])

    /// One kind of dash, apostrophe and space, so the rest needn't allow for every kind.
    static func simplified(_ text: String) -> String {
        text.replacingOccurrences(of: "[–—−]", with: "-", options: .regularExpression)
            .replacingOccurrences(of: "’", with: "'")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    /// Whole words only, so "Ian" isn't found in "Brian".
    private static func contains(_ words: String, in text: String) -> Bool {
        guard !words.isEmpty else { return false }
        let pattern = #"(?i)(?<!\w)"# + NSRegularExpression.escapedPattern(for: words) + #"(?!\w)"#
        return text.range(of: pattern, options: .regularExpression) != nil
    }

    static func matches(_ pattern: String, in text: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }

    static func allMatches(_ pattern: String, in text: String) -> [(range: Range<String.Index>, groups: [String?])] {
        guard let expression = try? NSRegularExpression(pattern: pattern) else {
            assertionFailure("Bad pattern: \(pattern)")
            return []
        }
        return expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let range = Range(match.range, in: text) else { return nil }
            let groups = (1..<max(match.numberOfRanges, 1)).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } }
            return (range, groups)
        }
    }
}
