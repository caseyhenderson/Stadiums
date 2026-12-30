//
//  StadiumDetail.swift
//  Stadiums
//
//  Created by Casey Henderson on 02/04/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
// The View that is displayed when a user selects a stadium.

import SwiftUI
import MapKit


/// A ground's page: its photo and name, one main button, then your visits and how to get there.
struct StadiumDetail: View {
    @Environment(UserData.self) private var userData
    /// Empty if the log can't be opened.
    @Environment(VisitLog.self) private var visitLog: VisitLog?
    /// Low on an iPhone on its side.
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.dynamicTypeSize) private var textSize
    var stadium: Stadium

    @State private var form: VisitForm.Subject?
    @State private var isConfirmingDelete = false

    var body: some View {
        // Scrolls, as the list of visits can be any length.
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                photo
                VStack(alignment: .leading, spacing: 20) {
                    title
                    buttons
                    visits
                    gettingThere
                    Text(stadium.credit).font(.footnote).foregroundStyle(Color.quiet)
                }
                .padding(.horizontal, 16)
                // Lines of text get hard to follow when they're too long.
                .frame(maxWidth: 800, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .padding(.bottom, 24)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .ignoresSafeArea(edges: .top)
        .toolbar { toolbar }
        .sheet(item: $form) { VisitForm($0) }
        .feel(.success, from: .more, trigger: visitLog?.visits(to: stadium.id).count ?? 0) { $1 > $0 }
        .feel(.impact(weight: .light), from: .more, trigger: userData.wantsToVisit(stadium)) { $1 }
    }

    private var photo: some View {
        // The frame comes first, so a wide photo can't stretch the page.
        Color.clear
            .frame(maxWidth: .infinity)
            // Lower on an iPhone on its side, so the name and main button still show.
            .frame(height: height == .compact ? 170 : 320)
            .overlay { stadium.image(.large).resizable().scaledToFill() }
            .clipped()
            .overlay(alignment: .bottomLeading) { visitedTag.padding(16) }
    }

    @ViewBuilder private var visitedTag: some View {
        if userData.isFavourite(stadium) {
            let count = visitLog?.visits(to: stadium.id).count ?? 1
            Label(count == 2 ? "Visited twice" : count > 2 ? "Visited \(count) times" : "Visited", systemImage: "checkmark")
                .font(.subheadline.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color.pitchFill, in: .capsule)
        }
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(stadium.name).font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
                if userData.isTheirClub(stadium) { ClubHeart() }
            }
            Text("\(Club.shortName(stadium.club)) · \(stadium.category.rawValue)").font(.headline)
            Text(place).font(.subheadline).foregroundStyle(Color.quiet)
        }
    }

    /// Such as "Liverpool, Merseyside · 29 miles from home".
    private var place: String {
        let town = stadium.city == stadium.county ? stadium.city : "\(stadium.city), \(stadium.county)"
        if userData.isTheirClub(stadium) { return "\(town) · your home ground" }
        guard let home = userData.home else { return town }
        let unit = userData.profile.distanceUnit, distance = home.coordinates.distance(to: stadium.coordinates)
        // Rounds to 0 for a ground in the home town.
        return unit.value(of: distance) < 1 ? town : "\(town) · \(unit.text(distance)) from home"
    }

    private var buttons: some View {
        VStack(spacing: 10) {
            if visitLog != nil {
                Button { form = .new(stadium) } label: { Label("Log a visit", systemImage: "plus") }
                    .buttonStyle(MainButtonStyle())
            } else {
                Button(userData.isFavourite(stadium) ? "Mark as not visited" : "Mark as visited", action: toggleVisited)
                    .buttonStyle(MainButtonStyle())
            }
            // One above the other when the text is large.
            let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                let isWanted = userData.wantsToVisit(stadium)
                Button { userData.toggleWantToVisit(stadium) } label: {
                    Label { Text(isWanted ? "On your list" : "Want to visit") } icon: {
                        Image(systemName: isWanted ? "bookmark.fill" : "bookmark").foregroundStyle(Color.wanted)
                    }
                }
                .accessibilityLabel(isWanted ? "Remove from Want to visit" : "Add to Want to visit")
                // What someone using Voice Control can say, starting with what they see.
                .accessibilityInputLabels(isWanted ? ["On your list", "Remove from Want to visit"] : ["Want to visit", "Add to Want to visit"])
                Button { stadium.openDirections(by: userData.profile.transport) } label: {
                    Label { Text("Directions") } icon: {
                        Image(systemName: "arrow.triangle.turn.up.right.diamond").foregroundStyle(Color.pitch)
                    }
                }
            }
            .buttonStyle(QuietButtonStyle())
        }
        .confirmationDialog("Delete all your visits to \(stadium.name)?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete visits", role: .destructive) { visitLog?.deleteAll(stadiumID: stadium.id) }
        } message: {
            Text("Their details can't be recovered.")
        }
    }

    @ViewBuilder private var visits: some View {
        if let visits = visitLog?.visits(to: stadium.id), !visits.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Your visits").font(.title3.bold()).accessibilityAddTraits(.isHeader)
                ForEach(visits) { visit in
                    if visit.isQuick {
                        // Nothing to show yet, so go straight to filling it in.
                        Button { form = VisitForm.Subject(editing: visit, at: stadium) } label: {
                            VisitRow(title: visit.dateText, subtitle: "Add details", symbol: "square.and.pencil")
                        }
                    } else {
                        NavigationLink(value: VisitLink(id: visit.id)) {
                            VisitRow(title: visit.dateText, subtitle: visit.summary, symbol: "chevron.forward")
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var gettingThere: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Getting there").font(.title3.bold()).accessibilityAddTraits(.isHeader)
            // A picture of the area. It takes no swipes, so the page always scrolls. "Directions" opens Apple Maps.
            MapView(coordinate: stadium.locationCoordinate)
                .frame(height: 160)
                .clipShape(.rect(cornerRadius: 18))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            NavigationLink(value: AwayDayLink.near(StartingPlace(stadium))) {
                Label { Text("Grounds nearby") } icon: { Image(systemName: "signpost.right.and.left").foregroundStyle(Color.pitch) }
            }
            .buttonStyle(QuietButtonStyle())
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            ShareLink(item: stadium.mapLink, subject: Text(stadium.name), message: Text(stadium.name)) {
                Label("Share this ground", systemImage: "square.and.arrow.up")
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                if visitLog != nil {
                    let isVisited = userData.isFavourite(stadium)
                    Button(isVisited ? "Mark as not visited" : "Mark as visited", systemImage: isVisited ? "xmark.circle" : "checkmark.circle",
                           action: toggleVisited)
                }
                if let article = URL(string: stadium.wikiLink) {
                    Link(destination: article) { Label("Read on Wikipedia", systemImage: "book") }
                }
            } label: {
                Label("More", systemImage: "ellipsis")
            }
        }
    }

    private func toggleVisited() {
        guard let visitLog else { return userData.toggleFavourite(stadium) }
        if userData.isFavourite(stadium) {
            if visitLog.hasDetails(stadiumID: stadium.id) {
                isConfirmingDelete = true
            } else {
                visitLog.deleteAll(stadiumID: stadium.id)
            }
        } else {
            visitLog.markVisited(stadiumID: stadium.id)
        }
    }
}

private struct VisitRow: View {
    var title: String
    var subtitle: String
    var symbol: String

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(title)
                if !subtitle.isEmpty {
                    Text(subtitle).font(.subheadline).foregroundStyle(Color.quiet).lineLimit(2)
                }
            }
            Spacer()
            Image(systemName: symbol).foregroundStyle(Color.quiet).accessibilityHidden(true)
        }
        .card()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack { StadiumDetail(stadium: UserData().stadiums[0]) }.environment(UserData())
}
