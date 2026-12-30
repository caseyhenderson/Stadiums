import SwiftUI

/// Opens a visit from a list. This passes the ID, not the visit, so nothing holds on to one that's been deleted.
struct VisitLink: Hashable {
    let id: UUID
}

struct VisitDetail: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(UserData.self) private var userData
    @Environment(VisitLog.self) private var visitLog: VisitLog?
    let id: UUID
    @State private var editing: VisitForm.Subject?
    @State private var isConfirmingDelete = false
    @State private var isShowingError = false
    @State private var openPhoto: OpenPhoto?

    private struct OpenPhoto: Identifiable { let id: UUID }

    private var visit: Visit? { visitLog?.visits.first { $0.id == id } }

    var body: some View {
        Group {
            if let visit {
                details(of: visit)
            } else {
                // Deleted, perhaps from the watch.
                ContentUnavailableView("This visit was deleted", systemImage: "trash")
            }
        }
        .navigationTitle("Visit")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { VisitForm($0) }
        .alert("Your visit couldn't be deleted", isPresented: $isShowingError) { Button("OK") {} }
    }

    private func details(of visit: Visit) -> some View {
        let stadium = userData.stadiums.first { $0.id == visit.stadiumID }
        let photos = visit.sortedPhotos
        return List {
            Section {
                if let stadium {
                    NavigationLink(value: stadium) { LabeledContent("Stadium", value: stadium.name) }
                } else {
                    LabeledContent("Stadium", value: Visit.formerStadium)
                }
                LabeledContent("Date", value: visit.dateText)
                if let match = visit.matchText { LabeledContent("Match", value: match) }
                if !visit.companions.isEmpty { LabeledContent("With", value: visit.companions) }
                if !visit.note.isEmpty { LabeledContent("Note", value: visit.note) }
            }
            if !photos.isEmpty {
                Section(titled: "Photos") {
                    ScrollView(.horizontal) {
                        HStack(spacing: 12) {
                            ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                                Button { openPhoto = OpenPhoto(id: photo.id) } label: {
                                    VisitThumbnail(id: photo.id, data: photo.data, side: 120)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Photo \(index + 1) of \(photos.count)")
                            }
                        }
                    }
                }
            }
            Section {
                Button("Delete visit", role: .destructive) { isConfirmingDelete = true }
                    .foregroundStyle(Color.danger)
                    .confirmationDialog("Delete this visit?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                        Button("Delete", role: .destructive) { delete(visit) }
                    } message: {
                        Text("This can't be undone.")
                    }
            }
        }
        .fullScreenCover(item: $openPhoto) { VisitPhotoViewer(photos: photos.map { DraftPhoto(id: $0.id, data: $0.data ?? Data()) }, selected: $0.id) }
        .toolbar {
            Button("Edit") { editing = VisitForm.Subject(editing: visit, at: stadium) }
        }
    }

    private func delete(_ visit: Visit) {
        do {
            try visitLog?.delete(visit)
            dismiss()
        } catch {
            isShowingError = true
        }
    }
}
