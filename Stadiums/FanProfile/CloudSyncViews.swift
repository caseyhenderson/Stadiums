import SwiftUI

/// The iCloud part of the profile: the switch, how syncing is going, and a way to delete the iCloud copy.
struct CloudSyncSection: View {
    @Environment(CloudKitLog.self) private var cloudLog: CloudKitLog?
    @State private var isConfirmingDelete = false
    @State private var isConfirmingAccount = false
    @State private var isShowingError = false

    var body: some View {
        // Missing if the visit log couldn't be opened.
        if let cloudLog {
            VStack(alignment: .leading, spacing: 8) {
                Text("iCloud")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Toggle("Sync visits with iCloud", isOn: Binding { cloudLog.isOn == true } set: { isOn in
                    if isOn { cloudLog.turnOn() } else { cloudLog.turnOff() }
                })
                Text(cloudLog.status.explanation)
                    .font(.subheadline)
                    .foregroundStyle(Color.quiet)
                if cloudLog.status == .differentAccount {
                    Button("Use this iCloud account") { isConfirmingAccount = true }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                        .confirmationDialog("Add this device's visits to this iCloud account?", isPresented: $isConfirmingAccount, titleVisibility: .visible) {
                            Button("Add visits") { cloudLog.useDifferentAccount() }
                        } message: {
                            Text("Any visits already in that account will be added to this device too.")
                        }
                }
                if cloudLog.hasCloudCopy {
                    Button("Delete from iCloud", role: .destructive) { isConfirmingDelete = true }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                        .tint(.danger)
                        .confirmationDialog("Delete your visits from iCloud?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                            Button("Delete from iCloud", role: .destructive) { delete(using: cloudLog) }
                        } message: {
                            Text("They'll stay on this device and any others that already have them. Syncing will be turned off.")
                        }
                }
            }
            .padding(.horizontal)
            .alert("Your visits couldn't be deleted from iCloud", isPresented: $isShowingError) {
                Button("OK") {}
            } message: {
                Text("Check your connection and that you're signed in to iCloud, then try again.")
            }
        }
    }

    private func delete(using cloudLog: CloudKitLog) {
        Task {
            do { try await cloudLog.deleteFromCloud() } catch { isShowingError = true }
        }
    }
}

/// Asks once whether to sync, as notes and photos stayed on the device before.
struct CloudSyncQuestion: View {
    @Environment(CloudKitLog.self) private var cloudLog: CloudKitLog?

    var body: some View {
        if let cloudLog, cloudLog.isOn == nil {
            VStack(alignment: .leading, spacing: 8) {
                Text("Keep your visits on all your devices?").font(.headline)
                Text("Your visits, notes and photos will be saved in your own iCloud, where only you can see them. You can change this in your profile.")
                    .font(.subheadline)
                    .foregroundStyle(Color.quiet)
                // Side by side if there's room.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { buttons(for: cloudLog) }
                    VStack(alignment: .leading, spacing: 12) { buttons(for: cloudLog) }
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder
    private func buttons(for cloudLog: CloudKitLog) -> some View {
        // In a list, buttons need a style of their own or a tap anywhere presses them all.
        Button("Turn on") { cloudLog.turnOn() }.buttonStyle(.borderedProminent).tint(.pitchFill).controlSize(.large)
        Button("Not now") { cloudLog.turnOff() }.buttonStyle(.bordered).controlSize(.large)
    }
}

extension CloudKitLog.Status {
    var explanation: String {
        switch self {
        case .off: "Your visits are only on this device."
        case .waiting: "Waiting to sync. Your visits are safe on this device."
        case .upToDate: "Up to date."
        case .signedOut: "Sign in to iCloud in Settings to sync. Your visits are safe on this device."
        case .notReady: "iCloud isn't ready yet. Check Settings for anything it needs. Your visits are safe on this device."
        case .storageFull: "Your iCloud storage is full, so syncing has stopped. Your visits are safe on this device."
        case .differentAccount: "A different iCloud account is signed in, so syncing has stopped."
        case .removed: "Your visits were deleted from iCloud, so syncing was turned off. They're still on this device."
        case .failed: "Syncing has stopped. It'll try again when you next open the app. Your visits are safe on this device."
        }
    }
}
