import SwiftUI

/// Adds a visit, or edits one. Every field can be left empty.
struct VisitForm: View {
    enum Subject: Identifiable {
        case new(Stadium), existing(Visit, Stadium?)

        var id: String {
            switch self {
            case .new(let stadium): "new-\(stadium.id)"
            case .existing(let visit, _): visit.id.uuidString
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
    /// Nil on a device that can't read descriptions. The rest of the form does everything without it.
    @State private var reader = VisitReader.current
    @State private var description = ""
    @State private var isReading = false
    @FocusState private var isDescribing: Bool
    @State private var readingResult: String?
    /// The details before and after they were last filled in from the description.
    @State private var lastFill: (before: VisitDetails, after: VisitDetails)?

    init(_ subject: Subject) {
        self.subject = subject
        let details = switch subject {
        case .new(let stadium): VisitDetails(newVisitTo: stadium)
        case .existing(let visit, let stadium): VisitDetails(visit, at: stadium)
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
                if let reader { descriptionSection(reader) }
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
                    Text("Match")
                } footer: {
                    if hasOneScore { Text("Add both scores, or leave both empty.") }
                }
                Section("Your day") {
                    TextField("Who you went with", text: $details.companions).marked(isFilledIn(\.companions))
                    TextField("Note", text: $details.note).marked(isFilledIn(\.note))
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

    private func descriptionSection(_ reader: VisitReader) -> some View {
        Section {
            TextField("Describe your day", text: $description, prompt: Text("Beat Everton 2–1 with Dad, freezing"), axis: .vertical)
                .lineLimit(2...6)
                .focused($isDescribing)
                .accessibilityLabel("Describe your day")
                .accessibilityIdentifier("description")
            Button {
                Task { await fillIn(with: reader) }
            } label: {
                HStack {
                    Label("Fill in the form", systemImage: "sparkles")
                    if isReading {
                        Spacer()
                        ProgressView()
                    }
                }
            }
            .disabled(isReading || description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } header: {
            Text("Describe your day")
        } footer: {
            Text(readingResult ?? "Your words are read on this device and never sent anywhere.")
        }
    }

    private func fillIn(with reader: VisitReader) async {
        isReading = true
        // The keyboard would cover the fields that are about to be filled in.
        isDescribing = false
        defer { isReading = false }
        do {
            let text = description
            let words = try await reader.pick(text)
            // Filling in again starts from what the person entered, not from the last attempt.
            let before = lastFill.map { details.undoing(from: $0.before, to: $0.after) } ?? details
            let matcher = VisitTextMatcher(clubs: clubs, homeTeam: groundTeam, favouriteTeam: userData.favouriteClub.name)
            let after = matcher.fill(before, suggestedDate: isNew ? original.date : nil, from: text, words: words)
            withAnimation { details = after }
            lastFill = (before, after)
            readingResult = after == before ? "There was nothing to fill in. You can use the fields below."
                : "The marked fields are filled in. Check them before you save."
        } catch {
            readingResult = "That couldn't be read. You can use the fields below."
        }
        if let readingResult { AccessibilityNotification.Announcement(readingResult).post() }
    }

    private var groundTeam: String {
        switch subject {
        case .new(let stadium): stadium.homeTeam
        case .existing(_, let stadium): stadium?.homeTeam ?? ""
        }
    }

    /// Whether a field still holds what was filled in, rather than something the person entered.
    private func isFilledIn<Value: Equatable>(_ field: KeyPath<VisitDetails, Value>) -> Bool {
        guard let lastFill else { return false }
        return lastFill.after[keyPath: field] != lastFill.before[keyPath: field]
            && details[keyPath: field] == lastFill.after[keyPath: field]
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
            case .existing(let visit, let stadium): try visitLog?.update(visit, with: details, at: stadium)
            }
            dismiss()
        } catch {
            isShowingError = true
        }
    }
}

private extension View {
    /// Shows that a field was filled in from the description. The bar means it doesn't rely on colour.
    func marked(_ isMarked: Bool) -> some View {
        accessibilityHint(isMarked ? "Filled in from your description" : "")
            .listRowBackground(isMarked ? FilledInBackground() : nil)
    }
}

private struct FilledInBackground: View {
    var body: some View {
        Color(.secondarySystemGroupedBackground)
            .overlay(Color.accentColor.opacity(0.12))
            .overlay(alignment: .leading) { Color.accentColor.frame(width: 4) }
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
                TextField(title, text: $name, prompt: Text("Any team"))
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
            TextField(title, text: text, prompt: Text("–"))
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
        }
    }

    /// Text rather than a number, so it updates with every key and Save never misses the last one.
    private var text: Binding<String> {
        Binding { score.map(String.init) ?? "" } set: { score = Int($0.filter(\.isNumber).prefix(2)) }
    }
}
