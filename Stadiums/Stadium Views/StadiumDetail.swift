//
//  StadiumDetail.swift
//  Stadiums
//
//  Created by Casey Henderson on 02/04/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
// The View that is displayed when a user selects a stadium. Map of the surrounding area at the top, circular image in the middle, credit as caption and stadium info towards the bottom. Wikipedia, visited and want to visit buttons there too.

import SwiftUI
import MapKit


struct StadiumDetail: View {
        @Environment(UserData.self) var userData
        /// Empty if the log can't be opened.
        @Environment(VisitLog.self) private var visitLog: VisitLog?
        var stadium: Stadium

        /// Regular on an iPad, unless it's sharing the screen.
        @Environment(\.horizontalSizeClass) private var width
        @State private var form: VisitForm.Subject?
        @State private var isConfirmingDelete = false

        /// Swiping on the map moves the map, not the page. So it always leaves most of the screen free for scrolling,
        /// even with an iPhone or iPad on its side, or in a small window.
        private func mapHeight(in available: CGFloat) -> CGFloat {
            min(max(available * 0.4, 160), width == .regular ? 480 : 300)
        }

        var body: some View {
            // Scrolls, as the list of visits can be any length.
            ScrollView { details }
                .ignoresSafeArea(edges: .top)
                .sheet(item: $form) { VisitForm($0) }
                .feel(.success, from: .more, trigger: visitLog?.visits(to: stadium.id).count ?? 0) { $1 > $0 }
                .feel(.impact(weight: .light), from: .more, trigger: userData.wantsToVisit(stadium)) { $1 }
        }

        @ViewBuilder private var visitButtons: some View {
            let isVisited = userData.isFavourite(stadium)
            Button(action: toggleVisited) {
                Label {
                    // Green words on pale green are too faint to read.
                    Text(isVisited ? "Visited" : "Mark as visited").foregroundStyle(Color.primary)
                } icon: {
                    Image(systemName: isVisited ? "checkmark.circle.fill" : "checkmark.circle")
                }
            }
            .buttonStyle(.bordered)
            .tint(.pitch)
            .accessibilityLabel(isVisited ? "Mark as not visited" : "Mark as visited")
            .confirmationDialog("Delete all your visits to \(stadium.name)?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                Button("Delete visits", role: .destructive) { visitLog?.deleteAll(stadiumID: stadium.id) }
            } message: {
                Text("Their details can't be recovered.")
            }

            let isWanted = userData.wantsToVisit(stadium)
            Button { userData.toggleWantToVisit(stadium) } label: {
                Label {
                    Text("Want to visit").foregroundStyle(Color.primary)
                } icon: {
                    Image(systemName: isWanted ? "bookmark.fill" : "bookmark")
                }
            }
            .buttonStyle(.bordered)
            .accessibilityLabel(isWanted ? "Remove from Want to visit" : "Add to Want to visit")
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

        @ViewBuilder private func links(to article: URL) -> some View {
            Link("View on Wikipedia", destination: article)
            ShareLink(item: article) { Text("Share") }
        }

        @ViewBuilder private var visits: some View {
            if let visitLog {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Your visits")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(visitLog.visits(to: stadium.id)) { visit in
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
                    Button { form = .new(stadium) } label: {
                        Label { Text("Log a visit").foregroundStyle(Color.primary) } icon: { Image(systemName: "plus") }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }

        private var details: some View {
        //contained in a vstack for layout purposes
            VStack {

                // mapview displaying local area.
 
                MapView(coordinate: stadium.locationCoordinate)
                    .edgesIgnoringSafeArea(.all)
                 // again change to .top if necessary still deciding
                 // also could set fixed height???????
                    .frame(maxWidth: .infinity)
                    .containerRelativeFrame(.vertical) { available, _ in mapHeight(in: available) }
            // image of stadium, cropped to be a nice circle.
                CircleImage(image: stadium.image(.large))
                    .offset(y: -130)
                    .padding(.bottom, -130)
            //credit for image
                Text(stadium.credit)
                    .font(.caption)
                    .padding(.horizontal)
            // another VStack, containing stadium name, club name, county, and visited and want to visit buttons.
                VStack(alignment: .leading) {
                    // stadium name as title
                    Text(stadium.name)
                        .font(.title)
                        .accessibilityAddTraits(.isHeader)
                // Smaller HStack containing club name and county name, which are aligned and subheadlines.
                HStack (alignment: .top) {
                    Text(stadium.club)
                            .font(.subheadline)
                    Spacer()
                    Text(stadium.county)
                            .font(.subheadline)
                }
                // Side by side if there's room, otherwise one above the other.
                ViewThatFits(in: .horizontal) {
                    HStack { visitButtons }
                    VStack(alignment: .leading) { visitButtons }
                }
                .controlSize(.large)
                .padding(.top, 4)
                visits.padding(.top, 12)
                NavigationLink(value: AwayDayLink.near(StartingPlace(stadium))) {
                    Label { Text("Grounds nearby").foregroundStyle(Color.primary) } icon: { Image(systemName: "signpost.right.and.left") }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .padding(.top, 12)
            }
            .padding()

            
            // separate HStack containing the wikipedia button.
                if let link = URL(string: stadium.wikiLink) {
                    ViewThatFits(in: .horizontal) {
                        HStack { links(to: link) }
                        VStack { links(to: link) }
                    }
                    // Easier to tap than plain words, and blue on grey is too faint to read.
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .tint(.primary)
                }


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
        .padding(12)
        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 10))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

//struct StadiumDetail_Previews: PreviewProvider {
//    static var previews: some View {
//        let userData = UserData()
//        return StadiumDetail(stadium: userData.stadiums[0], favs: favs[]).environment(userData)
//    }
//}

// array of favs
// then set defaults
