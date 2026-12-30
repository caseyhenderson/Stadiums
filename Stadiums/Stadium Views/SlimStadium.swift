//
//  SlimStadium.swift
//  Stadiums
//
//  Created by Casey Henderson on 06/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//
// FIX LAYOUT
// FIXED LAYOUT (KINDA)
// will probably make this more fancy in future: at least it's not as much of a memory hog as it was though.
// slimmed down version of StadiumDetail for inclusion in StadiumList. Less memory used, better structure, slightly uglier design.
import SwiftUI

struct SlimStadium: View {
    var stadium: Stadium
    var showsCounty = false

    var body: some View {
        #if os(watchOS)
        HStack {
            photo
            name
        }
        #else
        VStack(alignment: .leading) {
            photo
            name
        }
        #endif
    }

    private var photo: some View {
        stadium.image(.small)
            .resizable()
            .frame(width: 50, height: 50)
            // The name says the same thing.
            .accessibilityHidden(true)
    }

    private var name: some View {
        VStack(alignment: .leading) {
            Text(stadium.name + " (" + stadium.club + ")")
                .font(.subheadline)
            if showsCounty {
                Text(stadium.county)
                    .font(.caption)
                    .foregroundStyle(Color.quiet)
            }
        }
    }
}
