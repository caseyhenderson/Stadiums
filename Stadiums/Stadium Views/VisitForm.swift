import PhotosUI
import SwiftUI

/// Adds a visit, or edits one. Every field can be left empty.
struct VisitForm: View {
    enum Subject: Identifiable {
        /// A visit is passed as a copy, as another device could delete the real one while this is open.
        case new(Stadium), existing(VisitCopy, VisitDetails, Stadium?)

        init(editing visit: Visit, at stadium: Stadium?) {
            self = .existing(visit.copy, VisitDetails(visit, at: stadium), stadium)
        }

        var id: String {
            switch self {
            case .new(let stadium): "new-\(stadium.id)"
            case .existing(let visit, _, _): visit.id.uuidString
            }
        }
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(UserData.self) private var userData
    @Environment(VisitLog.self) private var visitLog: VisitLog?
    let subject: Subject
    @State private var details: VisitDetails
    @State private var original: VisitDetails
    @State private var isShowingError = false
    @State private var isLoadingPhotos = false
    @State private var isConfirmingCancel = false
    @State private var description = ""
    @State private var isReading = false
    @FocusState private var isDescribing: Bool
    @State private var readingResult: String?
    @State private var pickedTicket: PhotosPickerItem?
    private enum Source { case description, ticket }
    /// The details before and after they were last filled in from each.
    @State private var fills: [Source: (before: VisitDetails, after: VisitDetails)] = [:]

    init(_ subject: Subject) {
        self.subject = subject
        let details = switch subject {
        case .new(let stadium): VisitDetails(newVisitTo: stadium)
        case .existing(_, let details, _): details
        }
        _details = State(initialValue: details)
        _original = State(initialValue: details)
    }

    private var isNew: Bool {
        if case .new = subject { true } else { false }
    }

    private var hasChanges: Bool { details != original || !description.isEmpty }

    private var hasOneScore: Bool {
        (details.homeScore == nil) != (details.awayScore == nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                descriptionSection
                Section {
                    Toggle("I know the date", isOn: knowsDate)
                    if details.date != nil {
                        DatePicker("Date", selection: date, in: ...Date.now, displayedComponents: .date)
                            .marked(isFilledIn(\.date))
                    }
                }
                Section {
                    TeamField(title: "Home team", name: $details.homeTeam, clubs: clubs).marked(isFilledIn(\.homeTeam))
                    TeamField(title: "Away team", name: $details.awayTeam, clubs: clubs).marked(isFilledIn(\.awayTeam))
                    ScoreField(title: "Home score", score: $details.homeScore).marked(isFilledIn(\.homeScore))
                    ScoreField(title: "Away score", score: $details.awayScore).marked(isFilledIn(\.awayScore))
                } header: {
                    Text("Match").foregroundStyle(Color.quiet)
                } footer: {
                    Group {
                        if hasOneScore { Text("Add both scores, or leave both empty.") }
                    }
                    .foregroundStyle(Color.quiet)
                }
                Section(titled: "Your day") {
                    // The system's own hints are too pale to read.
                    TextField("Who you went with", text: $details.companions, prompt: Text("Who you went with").foregroundStyle(Color.quiet)).marked(isFilledIn(\.companions))
                    TextField("Note", text: $details.note, prompt: Text("Note").foregroundStyle(Color.quiet)).marked(isFilledIn(\.note))
                }
                VisitPhotosSection(photos: $details.photos, isLoading: $isLoadingPhotos)
            }
            .navigationTitle(isNew ? "Log a visit" : "Edit visit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if hasChanges { isConfirmingCancel = true } else { dismiss() }
                    }
                    .confirmationDialog("Discard your changes?", isPresented: $isConfirmingCancel, titleVisibility: .visible) {
                        Button("Discard changes", role: .destructive) { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(hasOneScore || isLoadingPhotos || isReading)
                }
            }
            .alert("Your visit couldn't be saved", isPresented: $isShowingError) {
                Button("OK") {}
            } message: {
                Text("Check that your device has free space, then try again.")
            }
        }
        // Swiping the sheet away would lose what's been typed.
        .interactiveDismissDisabled(hasChanges || isLoadingPhotos)
    }

    private var descriptionSection: some View {
        Section {
            TextField("Describe your day", text: $description, prompt: Text("Beat Everton 2–1 with Dad, freezing").foregroundStyle(Color.quiet),
                      axis: .vertical)
                .lineLimit(2...6)
                .focused($isDescribing)
                .accessibilityLabel("Describe your day")
                .accessibilityIdentifier("description")
            Button {
                Task { await fillIn() }
            } label: {
                HStack {
                    Label("Fill in the form", systemImage: reader.model == nil ? "text.badge.checkmark" : "sparkles")
                    if isReading {
                        Spacer()
                        ProgressView()
                    }
                }
            }
            .disabled(isReading || description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            // Like the visit's photos, this needs no permission. The app sees only the picture that's chosen.
            PhotosPicker(selection: $pickedTicket, matching: .images) {
                Label("Read a photo of a ticket", systemImage: "ticket")
            }
            .disabled(isReading)
        } header: {
            Text("Describe your day").foregroundStyle(Color.quiet)
        } footer: {
            Text(readingResult ?? "Your words and tickets are read on this device and never sent anywhere. The picture of a ticket isn't kept.").foregroundStyle(Color.quiet)
        }
        .onChange(of: pickedTicket) { _, item in
            guard let item else { return }
            Task { await readTicket(item) }
        }
    }

    private func fillIn() async {
        isReading = true
        // The keyboard would cover the fields that are about to be filled in.
        isDescribing = false
        defer { isReading = false }
        let text = description
        let words = await reader.pick(from: text, for: matcher)
        let isChanged = fill(from: .description) {
            matcher.fill($0, suggestedDate: isNew ? original.date : nil, from: text, words: words)
        }
        show(isChanged ? Self.filledIn : "There was nothing to fill in. You can use the fields below.")
    }

    private func readTicket(_ item: PhotosPickerItem) async {
        isReading = true
        isDescribing = false
        defer {
            isReading = false
            pickedTicket = nil
        }
        guard let picture = try? await item.loadTransferable(type: Data.self),
              let lines = try? await TicketReader.lines(in: picture) else {
            return show("That picture couldn't be read. You can use the fields below.")
        }
        let ticket = matcher.ticketDetails(in: lines)
        let isChanged = fill(from: .ticket) { matcher.fill($0, suggestedDate: isNew ? original.date : nil, from: ticket) }
        let isElsewhere = !ticket.homeTeam.isEmpty && ticket.homeTeam != groundTeam && clubs.contains { $0.name == groundTeam }
        show(!isChanged ? "No match was found on that picture. You can use the fields below."
             : isElsewhere ? "\(Self.filledIn) \(ticket.homeTeam) don't usually play here, so check it's the right ground."
             : Self.filledIn)
    }

    private static let filledIn = "The marked fields are filled in. Check them before you save."

    private var reader: VisitReader {
        VisitReader(usesAppleIntelligence: userData.profile.usesAppleIntelligence)
    }

    private var matcher: VisitTextMatcher {
        VisitTextMatcher(clubs: clubs, homeTeam: groundTeam, favouriteTeam: userData.hasChosenClub ? userData.favouriteClub.name : nil)
    }

    /// Filling in again starts from what the person entered, not from the last attempt.
    private func fill(from source: Source, with change: (VisitDetails) -> VisitDetails) -> Bool {
        let before = fills[source].map { details.undoing(from: $0.before, to: $0.after) } ?? details
        let after = change(before)
        withAnimation { details = after }
        fills[source] = (before, after)
        return after != before
    }

    private func show(_ result: String) {
        readingResult = result
        AccessibilityNotification.Announcement(result).post()
    }

    private var groundTeam: String {
        switch subject {
        case .new(let stadium): stadium.homeTeam
        case .existing(_, _, let stadium): stadium?.homeTeam ?? ""
        }
    }

    /// Whether a field still holds what was filled in, rather than something the person entered.
    private func isFilledIn<Value: Equatable>(_ field: KeyPath<VisitDetails, Value>) -> Bool {
        fills.values.contains { fill in
            fill.after[keyPath: field] != fill.before[keyPath: field] && details[keyPath: field] == fill.after[keyPath: field]
        }
    }

    private var clubs: [Club] { Club.all(in: userData.stadiums) }

    private var knowsDate: Binding<Bool> {
        Binding { details.date != nil } set: { details.date = $0 ? original.date ?? .now : nil }
    }

    private var date: Binding<Date> {
        Binding { details.date ?? .now } set: { details.date = $0 }
    }

    private func save() {
        do {
            switch subject {
            case .new(let stadium): try visitLog?.add(details, to: stadium)
            case .existing(let visit, let before, let stadium): try visitLog?.update(visit, from: before, to: details, at: stadium)
            }
            dismiss()
        } catch {
            isShowingError = true
        }
    }
}

private extension View {
    /// Shows that a field was filled in from the description or a ticket. The bar means it doesn't rely on colour.
    func marked(_ isMarked: Bool) -> some View {
        accessibilityHint(isMarked ? "Filled in for you" : "")
            .listRowBackground(isMarked ? FilledInBackground() : nil)
    }
}

private struct FilledInBackground: View {
    var body: some View {
        Color(.secondarySystemGroupedBackground)
            .overlay(Color.pitch.opacity(0.12))
            .overlay(alignment: .leading) { Color.pitch.frame(width: 4) }
    }
}

/// Any name can be typed, for teams that aren't in the app. The menu fills in one that is.
private struct TeamField: View {
    let title: String
    @Binding var name: String
    let clubs: [Club]

    var body: some View {
        LabeledContent(title) {
            HStack {
                TextField(title, text: $name, prompt: Text("Any team").foregroundStyle(Color.quiet))
                    .multilineTextAlignment(.trailing)
                    .textInputAutocapitalization(.words)
                Menu {
                    ForEach(clubs) { club in
                        Button(club.name) { name = club.name }
                    }
                } label: {
                    Image(systemName: "chevron.up.chevron.down")
                        // The smallest size that's easy to tap.
                        .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                        // Reaches into the space around the row instead of making it taller.
                        .padding(.vertical, -11)
                }
                .accessibilityLabel("Choose \(title.lowercased())")
            }
        }
    }
}

private struct ScoreField: View {
    let title: String
    @Binding var score: Int?

    var body: some View {
        LabeledContent(title) {
            TextField(title, text: text, prompt: Text("–").foregroundStyle(Color.quiet))
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
        }
    }

    /// Text rather than a number, so it updates with every key and Save never misses the last one.
    private var text: Binding<String> {
        Binding { score.map(String.init) ?? "" } set: { score = Int($0.filter(\.isNumber).prefix(2)) }
    }
}
