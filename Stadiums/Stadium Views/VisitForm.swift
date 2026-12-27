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

    private var hasOneScore: Bool {
        (details.homeScore == nil) != (details.awayScore == nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("I know the date", isOn: knowsDate)
                    if details.date != nil {
                        DatePicker("Date", selection: date, in: ...Date.now, displayedComponents: .date)
                    }
                }
                Section {
                    TeamField(title: "Home team", name: $details.homeTeam, clubs: clubs)
                    TeamField(title: "Away team", name: $details.awayTeam, clubs: clubs)
                    ScoreField(title: "Home score", score: $details.homeScore)
                    ScoreField(title: "Away score", score: $details.awayScore)
                } header: {
                    Text("Match")
                } footer: {
                    if hasOneScore { Text("Add both scores, or leave both empty.") }
                }
                Section("Your day") {
                    TextField("Who you went with", text: $details.companions)
                    TextField("Note", text: $details.note)
                }
                VisitPhotosSection(photos: $details.photos, isLoading: $isLoadingPhotos)
            }
            .navigationTitle(isNew ? "Log a visit" : "Edit visit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if details == original { dismiss() } else { isConfirmingCancel = true }
                    }
                    .confirmationDialog("Discard your changes?", isPresented: $isConfirmingCancel, titleVisibility: .visible) {
                        Button("Discard changes", role: .destructive) { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(hasOneScore || isLoadingPhotos)
                }
            }
            .alert("Your visit couldn't be saved", isPresented: $isShowingError) {
                Button("OK") {}
            } message: {
                Text("Check that your device has free space, then try again.")
            }
        }
        // Swiping the sheet away would lose what's been typed.
        .interactiveDismissDisabled(details != original || isLoadingPhotos)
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
