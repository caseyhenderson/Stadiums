//
//  SlimStadium.swift
//  Stadiums
//
//  Created by Casey Henderson on 06/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//
// One stadium in a list: its photo, name and club, and whether it's been visited.
import SwiftUI

struct SlimStadium: View {
    @Environment(UserData.self) private var userData
    @Environment(\.dynamicTypeSize) private var textSize
    var stadium: Stadium
    var showsCounty = false

    var body: some View {
        #if os(watchOS)
        HStack {
            VStack(alignment: .leading) {
                Text(stadium.name).font(.headline)
                Text(Club.shortName(stadium.club)).font(.caption).foregroundStyle(Color.quiet)
                if showsCounty { county }
            }
            Spacer(minLength: 0)
            mark
        }
        .accessibilityElement(children: .combine)
        #else
        Group {
            if textSize.isAccessibilitySize {
                // The largest text needs the whole width.
                VStack(alignment: .leading, spacing: 8) {
                    HStack { photo; Spacer(); mark }
                    words
                }
            } else {
                HStack(spacing: 12) { photo; words; Spacer(minLength: 0); mark }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        #endif
    }

    private var county: some View {
        Text(stadium.county).font(.caption).foregroundStyle(Color.quiet)
    }

    #if !os(watchOS)
    private var photo: some View { GroundPhoto(stadium: stadium, side: 52) }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(stadium.name).font(.headline)
                if userData.isTheirClub(stadium) { ClubHeart() }
            }
            Text(Club.shortName(stadium.club)).font(.subheadline).foregroundStyle(Color.quiet)
            if showsCounty { county }
        }
    }
    #endif

    /// Two shapes as well as two colours.
    @ViewBuilder private var mark: some View {
        if userData.isFavourite(stadium) {
            Image(systemName: "checkmark.circle.fill").imageScale(.large).foregroundStyle(Color.pitch).accessibilityLabel("visited")
        }
        if userData.wantsToVisit(stadium) {
            Image(systemName: "bookmark.fill").imageScale(.large).foregroundStyle(Color.wanted).accessibilityLabel("want to visit")
        }
    }
}

/// A small square photo. It says nothing aloud, as the name is always beside it.
struct GroundPhoto: View {
    let stadium: Stadium
    let side: CGFloat

    var body: some View {
        stadium.image(.small)
            .resizable()
            .scaledToFill()
            .frame(width: side, height: side)
            .clipShape(.rect(cornerRadius: 10))
            .accessibilityHidden(true)
    }
}

/// Marks the club someone chose.
struct ClubHeart: View {
    var body: some View {
        Image(systemName: "heart.fill").imageScale(.small).foregroundStyle(Color.pitch).accessibilityLabel("your club")
    }
}

extension UserData {
    /// Whether this is the ground of the club they chose. The club shown before that is only a default.
    func isTheirClub(_ stadium: Stadium) -> Bool {
        hasChosenClub && stadium.clubID == favouriteClub.id
    }
}
