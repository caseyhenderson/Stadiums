import SwiftUI

/// The screens opened from the profile's gear.
enum SettingsLink: Hashable {
    case settings, club, about, privacy, credits
}

/// Everything someone can change, in one place. Each change is saved as it's made.
///
/// Text size, dark mode, contrast and motion aren't here, because the app follows the iPhone's own settings.
struct SettingsView: View {
    @Environment(UserData.self) private var userData
    @Environment(StadiumAlerts.self) private var stadiumAlerts
    @Environment(VisitLog.self) private var visitLog: VisitLog?
    @State private var isAddingPastVisits = false

    var body: some View {
        // Lets the switches below change `userData` directly. `@Bindable` replaces `@ObservedObject` for this.
        @Bindable var userData = userData
        Form {
            ProfileEditor(profile: $userData.profile)
            if stadiumAlerts.isAvailable { alerts($userData.profile.notificationPreference) }
            awayDays($userData.profile)
            if VisitReader.appleIntelligence != nil {
                // Without Apple Intelligence there's nothing to choose.
                Section(titled: "Smart features") {
                    Toggle(isOn: $userData.profile.usesAppleIntelligence) {
                        Text("Use Apple Intelligence")
                        Text("Fills in a visit from your description. When it's off, a simpler method is used, which misses more names. Both stay on this device.")
                            .foregroundStyle(Color.quiet)
                    }
                }
            }
            reading($userData.profile)
            CloudSyncSection()
            if let visitLog {
                Section(titled: "Past visits") {
                    Button("Add past visits") { isAddingPastVisits = true }
                        .sheet(isPresented: $isAddingPastVisits) { BeenBeforeView(visitLog: visitLog) }
                }
            }
            Section {
                NavigationLink(value: SettingsLink.about) { Text("About Stadiums") }
                NavigationLink(value: SettingsLink.privacy) { Text("Privacy") }
                NavigationLink(value: SettingsLink.credits) { Text("Photo and data credits") }
            } header: {
                Text("About").foregroundStyle(Color.quiet)
            } footer: {
                Text("Text size, dark mode, contrast and motion follow your device's own settings.").foregroundStyle(Color.quiet)
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func alerts(_ isOn: Binding<Bool>) -> some View {
        Section {
            Toggle(isOn: isOn) {
                Text("When I arrive at a ground")
                Text("For grounds on your Want to visit list. Needs your location.").foregroundStyle(Color.quiet)
            }
        } header: {
            Text("Alerts").foregroundStyle(Color.quiet)
        } footer: {
            Text(alertStatus).foregroundStyle(Color.quiet)
        }
    }

    private var alertStatus: String {
        switch stadiumAlerts.status {
        case .off: "Alerts are off."
        case .on: userData.wantToVisit.isEmpty ? "Alerts are on. Add grounds to Want to visit to get them." : "Alerts are on."
        case .refused: stadiumAlerts.status.rawValue
        }
    }

    private func awayDays(_ profile: Binding<Profile>) -> some View {
        Section(titled: "Away days") {
            Picker("Grounds nearby", selection: profile.awayDayMiles) {
                ForEach(Profile.awayDayChoices, id: \.self) { Text(userData.profile.distanceUnit.text(miles: $0)).tag($0) }
            }
            Picker("Distances in", selection: profile.distanceUnit) {
                ForEach(DistanceUnit.allCases, id: \.self) { Text($0.name) }
            }
            Picker("I usually go by", selection: profile.transport) {
                ForEach(Transport.allCases, id: \.self) { Text($0.rawValue) }
            }
        }
    }

    private func reading(_ profile: Binding<Profile>) -> some View {
        Section(titled: "Reading and touch") {
            Toggle(isOn: profile.hasRoomierText) {
                Text("Roomier text")
                Text("More space between letters, words and lines, and plainer numbers.").foregroundStyle(Color.quiet)
            }
            // Only an iPhone can tap back.
            if UIDevice.current.userInterfaceIdiom == .phone {
                Picker(selection: profile.touch) {
                    ForEach(Touch.allCases, id: \.self) { Text($0.name) }
                } label: {
                    Text("Touch")
                    Text("Standard taps for a new badge. More also taps when you save a visit or change your list.").foregroundStyle(Color.quiet)
                }
            }
            Toggle(isOn: profile.celebrates) {
                Text("Celebrate new badges")
                Text("Shows a short message when you earn one.").foregroundStyle(Color.quiet)
            }
        }
    }
}

#Preview {
    NavigationStack { SettingsView() }.environment(UserData()).environment(StadiumAlerts())
}
