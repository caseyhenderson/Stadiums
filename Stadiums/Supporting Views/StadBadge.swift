//
//  StadBadge.swift
//  Stadiums
//
//  Created by Casey Henderson on 22/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import SwiftUI

struct StadBadge: View {
    let badge: Achievement
    /// Wider for larger text, but never wider than a phone, so long names wrap instead of pushing the badge off screen.
    @ScaledMetric(relativeTo: .caption) private var width = 180

    var body: some View {
        VStack(alignment: .center) {
            BadgePictureView(group: badge.group)
                .frame(width: 100, height: 100)
            VStack {
                Text(badge.name).bold()
                Text(badge.goal)
            }
                .font(.caption)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: min(width, 300))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Badge for \(badge.name), \(badge.goal)")
    }
}

struct StadBadge_Previews: PreviewProvider {
    static var previews: some View {
        StadBadge(badge: Achievement(id: "", name: "Preview Badge", goal: "10 grounds", group: .grounds, target: 10, progress: 10))
    }
}
