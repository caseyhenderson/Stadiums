//
//  Country.swift
//  Stadiums
//
//  Created by Casey Henderson on 22/06/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
// The work's done by CountryMap: this is the swift file containing the actual view displaying the national map.

import SwiftUI

/// The map with its key and filters.
struct Country: View {
    @Environment(UserData.self) private var userData
    @State private var filter = MapFilter()
    var open: (Stadium) -> Void

    var body: some View {
        let inLeague = userData.mapGrounds.filter(filter.isInLeague)
        let shown = inLeague.filter(filter.includes)
        CountryMap(grounds: shown, league: filter.league, area: inLeague.map(\.stadium), open: open)
            // It stops at the key, which would otherwise cover some grounds and Apple's "Legal" link.
            .ignoresSafeArea(edges: [.top, .horizontal])
            .overlay {
                if shown.isEmpty { noStadiums }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { MapKey(grounds: inLeague) }
            .toolbar { filterMenu }
    }

    private var noStadiums: some View {
        VStack(spacing: 12) {
            Text("No stadiums to show").font(.headline)
            Button("Clear filter") { filter = MapFilter() }.buttonStyle(.borderedProminent).tint(.pitchFill).controlSize(.large)
        }
        .padding()
        .background(.regularMaterial, in: .rect(cornerRadius: 16))
        .padding()
    }

    private var filterMenu: some View {
        Menu {
            Picker("League", selection: $filter.league) {
                Text("All leagues").tag(Stadium.Category?.none)
                ForEach(Stadium.Category.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
            }
            Picker("Visits", selection: $filter.status) {
                Text("Everything").tag(VisitStatus?.none)
                ForEach(VisitStatus.allCases, id: \.self) { Label($0.name, systemImage: $0.symbol).tag(Optional($0)) }
            }
            if filter.isOn {
                Button("Clear filter", systemImage: "xmark") { filter = MapFilter() }
            }
        } label: {
            Image(systemName: filter.isOn ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
        .accessibilityLabel("Filter the map")
        .accessibilityValue(filter.summary)
    }
}

/// What the pins mean, and how many of each there are in the chosen league.
private struct MapKey: View {
    let grounds: [MapGround]
    @Environment(\.verticalSizeClass) private var height
    @ScaledMetric(relativeTo: .footnote) private var side = 22

    var body: some View {
        // Side by side if there's room. Large text is stacked, or scrolls on a phone on its side, which has little height.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { items }
            if height == .compact {
                ScrollView(.horizontal) { HStack(spacing: 16) { items } }
            } else {
                VStack(alignment: .leading, spacing: 4) { items }
            }
        }
        .font(.footnote)
        .padding(.horizontal)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private var items: some View {
        ForEach(VisitStatus.allCases, id: \.self) { status in
            HStack(spacing: 6) {
                Image(systemName: status.symbol)
                    .font(.caption2.bold())
                    .foregroundStyle(.white)
                    .frame(width: side, height: side)
                    .background(Color(uiColor: status.color), in: .circle)
                    .accessibilityHidden(true)
                Text("\(status.name) \(grounds.filter { $0.status == status }.count)")
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
            }
        }
    }
}

struct Country_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack { Country { _ in } }.environment(UserData())
    }
}
