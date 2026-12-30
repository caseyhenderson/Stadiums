import SwiftUI

/// The version, who made the app and what's new.
struct AboutView: View {
    @State private var hasCopied = false
    @ScaledMetric(relativeTo: .largeTitle) private var side = 84

    /// Read from the app itself, so it can't go out of date.
    static var version: String {
        func value(_ key: String) -> String { Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "?" }
        return "\(value("CFBundleShortVersionString")) (\(value("CFBundleVersion")))"
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 8) {
                    Image(systemName: "sportscourt")
                        .resizable()
                        .scaledToFit()
                        .padding(side * 0.18)
                        .frame(width: side, height: side)
                        .foregroundStyle(.white)
                        .background(Color.pitchFill, in: .rect(cornerRadius: side * 0.23))
                        .accessibilityHidden(true)
                    Text("Stadiums").font(.title.bold()).accessibilityAddTraits(.isHeader)
                    Text("Version \(Self.version)").foregroundStyle(Color.quiet)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                Button(hasCopied ? "Copied" : "Copy version details") {
                    UIPasteboard.general.string = "Stadiums \(Self.version), \(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"
                    hasCopied = true
                }
            }
            Section(titled: "Who made it") {
                Text("Designed and built by Casey Henderson, for anyone who loves a football ground.")
                Link("The code on GitHub", destination: URL(staticString: "https://github.com/caseyhenderson/Stadiums"))
            }
            Section(titled: "What's new") {
                Text("Your stand: every ground is a seat, and it fills when you visit.")
                Text("A new map that groups nearby grounds and shows how many you've visited.")
                Text("Add years of past visits at once, from the welcome or Settings.")
                Text("Log each visit with its score, people, notes and photos.")
                Text("Badges for grounds, leagues and miles, and a recap of every season.")
                Text("Your visits can sync through your own iCloud.")
                Text("New colours, and every setting in one place.")
            }
            Section(titled: "Built so everyone can use it") {
                Text("Stadiums is made to work with VoiceOver, Voice Control, large text, dark mode, Increase Contrast and Reduce Motion.")
            }
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// What the app keeps and where, in a few words.
struct PrivacyView: View {
    var body: some View {
        List {
            Section(titled: "Your visits are yours") {
                Text("There's no account, no adverts and no tracking.").font(.headline)
                Text("Visits, notes and photos stay on your devices, and in your own iCloud if you turn it on.")
                Text("Your location is used only for alerts when you arrive at a ground. The app never keeps where you've been.")
                Text("Your home town stays on this device.")
                Text("A place you search for is sent to Apple Maps, only when you tap Search.")
                Text("\"Find past visits\" checks when and where your photos were taken, on this device, and only if you allow it. It never changes your photos.")
                Text("Descriptions and tickets are read on this device. The picture of a ticket isn't kept.")
            }
        }
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Who took each photo, with links to the original and its licence.
struct CreditsView: View {
    @Environment(UserData.self) private var userData

    var body: some View {
        List {
            Section {
                Text("Every photo has a free licence or is in the public domain. Club names belong to the clubs. Maps and places come from Apple.")
            }
            Section(titled: "Match results") {
                Text("The results since 2010 come from openfootball, whose volunteers share them with everyone. Some recent and cup matches are missing.")
                Link("openfootball on GitHub", destination: URL(staticString: "https://github.com/openfootball/england"))
            }
            Section(titled: "Photos") {
                ForEach(userData.stadiums.sorted { $0.name < $1.name }) { stadium in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(stadium.name).font(.headline)
                        Text(stadium.credit).font(.subheadline).foregroundStyle(Color.quiet)
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 24) { links(for: stadium) }
                            VStack(alignment: .leading, spacing: 0) { links(for: stadium) }
                        }
                        // Without a style of their own, a tap anywhere on the row would open them all.
                        .buttonStyle(.borderless)
                    }
                }
            }
        }
        .navigationTitle("Credits")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func links(for stadium: Stadium) -> some View {
        if let page = URL(string: stadium.sourceURL) {
            link("Original photo", to: page).accessibilityLabel("Original photo of \(stadium.name)")
        }
        if let licence = stadium.licenceURL.flatMap(URL.init(string:)) {
            link("Licence", to: licence).accessibilityLabel("Licence for the photo of \(stadium.name)")
        }
    }

    private func link(_ name: String, to url: URL) -> some View {
        Link(destination: url) { Text(name).frame(minHeight: 44).contentShape(Rectangle()) }
    }
}

#Preview("About") { NavigationStack { AboutView() } }
#Preview("Credits") { NavigationStack { CreditsView() }.environment(UserData()) }
