import PhotosUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// A photo from a visit. Like `Visit`, it's ready for iCloud: everything is optional or has a default.
@Model
final class VisitPhoto {
    var id = UUID()
    /// Photos are shown in the order they were added.
    var created = Date.now
    /// Kept in a separate file, so loading the list of visits doesn't load every photo.
    @Attribute(.externalStorage) var data: Data?
    var visit: Visit?

    init(id: UUID, created: Date, data: Data) {
        self.id = id
        self.created = created
        self.data = data
    }
}

/// A photo in the form, before or after it's saved.
struct DraftPhoto: Identifiable, Equatable {
    var id = UUID()
    let data: Data

    static func == (a: Self, b: Self) -> Bool { a.id == b.id }
}

extension Visit {
    static let mostPhotos = 10

    var sortedPhotos: [VisitPhoto] {
        (photos ?? []).sorted { $0.created < $1.created }
    }
}

/// Makes photos small enough to keep, and loads them for the screen.
@MainActor
enum VisitPhotoStore {
    private static let images: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 40_000_000 // bytes
        return cache
    }()

    /// Shrinks a photo and leaves out everything but the picture, such as where it was taken. Nil if it can't be read.
    nonisolated static func prepared(_ original: Data) async -> Data? {
        guard let image = resized(original, to: 2048) else { return nil }
        let result = NSMutableData()
        guard let file = CGImageDestinationCreateWithData(result, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(file, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        return CGImageDestinationFinalize(file) ? result as Data : nil
    }

    static func image(_ id: UUID, data: Data?, longestSide: Int) -> CGImage? {
        let key = "\(id)-\(longestSide)" as NSString
        if let image = images.object(forKey: key) { return image }
        guard let data, let image = resized(data, to: longestSide) else { return nil }
        images.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }

    nonisolated static func resized(_ data: Data, to longestSide: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            // Turns the picture the right way up, as that's saved separately in the original.
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: longestSide
        ] as CFDictionary)
    }
}

/// A square photo that fills its space.
struct VisitThumbnail: View {
    let id: UUID
    let data: Data?
    let side: CGFloat

    var body: some View {
        Group {
            if let image = VisitPhotoStore.image(id, data: data, longestSide: Int(side * 5)) {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
            } else {
                Image(systemName: "photo").foregroundStyle(Color.quiet).accessibilityHidden(true)
            }
        }
        .frame(width: side, height: side)
        .clipShape(.rect(cornerRadius: 8))
        .contentShape(Rectangle())
    }
}

/// The part of the form that adds and removes photos.
///
/// `PhotosPicker` shows the photo library outside the app and hands over only what's chosen, so it needs no permission.
struct VisitPhotosSection: View {
    @Binding var photos: [DraftPhoto]
    @Binding var isLoading: Bool
    @State private var picked: [PhotosPickerItem] = []
    @State private var failures = 0

    var body: some View {
        Section {
            if !photos.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                        ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                            VisitThumbnail(id: photo.id, data: photo.data, side: 88)
                                .accessibilityElement()
                                .accessibilityAddTraits(.isImage)
                                .accessibilityLabel("Photo \(index + 1) of \(photos.count)")
                                .overlay(alignment: .topTrailing) {
                                    Button { photos.removeAll { $0.id == photo.id } } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .symbolRenderingMode(.palette)
                                            .foregroundStyle(.white, .black.opacity(0.7))
                                            .frame(width: 44, height: 44, alignment: .topTrailing)
                                            .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Remove photo \(index + 1)")
                                }
                        }
                    }
                }
            }
            if isLoading {
                HStack {
                    ProgressView()
                    Text("Adding photos…")
                }
            } else if photos.count < Visit.mostPhotos {
                PhotosPicker(selection: $picked, maxSelectionCount: Visit.mostPhotos - photos.count, matching: .images) {
                    Label("Add photos", systemImage: "photo.badge.plus")
                }
            }
        } header: {
            Text("Photos").foregroundStyle(Color.quiet)
        } footer: {
            Group {
                if failures > 0 { Text(failures == 1 ? "One photo couldn't be added." : "\(failures) photos couldn't be added.") }
            }
            .foregroundStyle(Color.quiet)
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            Task { await add(items) }
        }
    }

    private func add(_ items: [PhotosPickerItem]) async {
        isLoading = true
        failures = 0
        // The keyboard comes back when the picker closes, and would cover the new photos.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        // One at a time, as full-size photos use a lot of memory.
        for item in items {
            if let original = try? await item.loadTransferable(type: Data.self),
               let data = await VisitPhotoStore.prepared(original) {
                photos.append(DraftPhoto(data: data))
            } else {
                failures += 1
            }
        }
        picked = []
        isLoading = false
    }
}

/// Shows a visit's photos one at a time, filling the screen.
struct VisitPhotoViewer: View {
    @Environment(\.dismiss) private var dismiss
    /// Copies, as another device could delete the real ones while this is open.
    let photos: [DraftPhoto]
    @State var selected: UUID

    var body: some View {
        NavigationStack {
            TabView(selection: $selected) {
                ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                    Group {
                        if let image = VisitPhotoStore.image(photo.id, data: photo.data, longestSide: 2048) {
                            Image(image, scale: 1, label: Text("Photo \(index + 1) of \(photos.count)")).resizable().scaledToFit()
                        } else {
                            ContentUnavailableView("This photo couldn't be opened", systemImage: "photo")
                        }
                    }
                    .tag(photo.id)
                }
            }
            .tabViewStyle(.page)
            .background(.black)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
        }
        .environment(\.colorScheme, .dark)
    }
}
