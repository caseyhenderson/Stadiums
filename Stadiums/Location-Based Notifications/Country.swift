//
//  Country.swift
//  Stadiums
//
//  Created by Casey Henderson on 22/06/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
// The work's done by CountryMap: this is the swift file containing the actual view displaying the national map.

import SwiftUI

/// The map, with its filters above and the chosen ground's card beneath.
///
/// Neither covers the map, so no ground and never Apple's "Legal" link is hidden.
struct Country: View {
    @Environment(UserData.self) private var userData
    /// Low on an iPhone on its side.
    @Environment(\.verticalSizeClass) private var height
    @State private var filter = MapFilter()
    @State private var chosenID: Int?
    @State private var zoom = CountryMap.Zoom()
    @State private var form: VisitForm.Subject?
    @AccessibilityFocusState private var isCardFocused: Bool
    var open: (Stadium) -> Void

    var body: some View {
        let inLeague = userData.mapGrounds.filter(filter.isInLeague)
        let shown = inLeague.filter(filter.includes)
        let chosen = shown.first { $0.stadium.id == chosenID }
        VStack(spacing: 0) {
            MapFilters(filter: $filter, grounds: userData.mapGrounds)
            // Beside the map when there's little height. `AnyLayout` moves the card without starting the map again.
            let layout = height == .compact ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
            layout {
                CountryMap(grounds: shown, league: filter.league, area: inLeague.map(\.stadium), zoom: zoom, chosenID: $chosenID)
                    .overlay { if shown.isEmpty { noStadiums } }
                    .overlay(alignment: .topTrailing) { zoomButtons }
                if let chosen {
                    MapCard(ground: chosen, open: { open(chosen.stadium) }, log: { form = .new(chosen.stadium) }, close: { chosenID = nil })
                        .frame(maxWidth: height == .compact ? 300 : .infinity)
                        .accessibilityFocused($isCardFocused)
                }
            }
        }
        .sheet(item: $form) { VisitForm($0) }
        // Takes VoiceOver to the card, which appears away from the pin.
        .onChange(of: chosenID) { _, id in
            if id != nil { isCardFocused = true }
        }
    }

    private var noStadiums: some View {
        VStack(spacing: 12) {
            Text("No grounds to show").font(.headline)
            Button("Show them all") { filter = MapFilter() }.buttonStyle(MainButtonStyle())
        }
        .fixedSize()
        .padding()
        .background(.regularMaterial, in: .rect(cornerRadius: 16))
        .padding()
    }

    /// For anyone who can't pinch.
    private var zoomButtons: some View {
        VStack(spacing: 8) {
            Button { zoom.closer() } label: { symbol("plus") }.accessibilityLabel("Zoom in")
            Button { zoom.further() } label: { symbol("minus") }.accessibilityLabel("Zoom out")
        }
        .padding(12)
    }

    private func symbol(_ name: String) -> some View {
        RoundSymbol(name: name, front: .pitch, back: Color(uiColor: .secondarySystemGroupedBackground))
            .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
    }
}

/// A symbol in a circle. Both grow with the text size, but not so far that they cover the map.
private struct RoundSymbol: View {
    @ScaledMetric(relativeTo: .body) private var size = 17.0
    let name: String
    let front: Color
    let back: Color

    var body: some View {
        let size = min(size, 30)
        Image(systemName: name)
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(front)
            .frame(width: max(44, size * 2.4), height: max(44, size * 2.4))
            .background(back, in: .circle)
            .contentShape(Circle())
    }
}

/// One choice at a time, with how many grounds each shows.
private struct MapFilters: View {
    @Binding var filter: MapFilter
    let grounds: [MapGround]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("All \(grounds.count)", MapFilter())
                chip("Visited \(count(.visited))", MapFilter(status: .visited))
                chip("Want to visit \(count(.wantToVisit))", MapFilter(status: .wantToVisit))
                chip("Not visited \(count(.notVisited))", MapFilter(status: .notVisited))
                ForEach(Stadium.Category.allCases, id: \.self) { chip($0.rawValue, MapFilter(league: $0)) }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(Color(uiColor: .systemGroupedBackground))
    }

    /// Counts the same grounds that the filter shows, so someone returning to a ground is in both lists.
    private func count(_ status: VisitStatus) -> Int {
        grounds.filter(MapFilter(status: status).includes).count
    }

    private func chip(_ name: String, _ choice: MapFilter) -> some View {
        let isChosen = filter == choice
        return Button { filter = choice } label: {
            Text(name)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(isChosen ? .white : .primary)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(isChosen ? Color.pitchFill : Color(uiColor: .secondarySystemGroupedBackground), in: .capsule)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// The chosen ground, with a button to log a visit.
private struct MapCard: View {
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(UserData.self) private var userData
    let ground: MapGround
    let open: () -> Void
    let log: () -> Void
    let close: () -> Void

    var body: some View {
        // The largest text needs the whole width.
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) : AnyLayout(HStackLayout(spacing: 8))
        layout {
            Button(action: open) {
                HStack(spacing: 12) {
                    if !textSize.isAccessibilitySize { GroundPhoto(stadium: ground.stadium, side: 56) }
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(ground.stadium.name).font(.headline)
                            if userData.isTheirClub(ground.stadium) { ClubHeart() }
                        }
                        Text(Club.shortName(ground.stadium.club)).font(.subheadline).foregroundStyle(Color.quiet)
                        Text(ground.statusText).font(.subheadline).foregroundStyle(Color.quiet)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens its page")
            HStack(spacing: 8) {
                Button(action: log) { RoundSymbol(name: "plus", front: .white, back: .pitchFill) }
                    .accessibilityLabel("Log a visit to \(ground.stadium.name)")
                    .accessibilityInputLabels(["Log a visit", "Log a visit to \(ground.stadium.name)"])
                Button(action: close) { RoundSymbol(name: "xmark", front: .primary, back: Color(uiColor: .tertiarySystemFill)) }
                    .accessibilityLabel("Close")
            }
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
    }
}

struct Country_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack { Country { _ in } }.environment(UserData())
    }
}
