//
//  StadBadge.swift
//  Stadiums
//
//  Created by Casey Henderson on 22/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import SwiftUI

struct StadBadge: View {
    var name: String
    /// Wider for larger text, but never wider than a phone, so long names wrap instead of pushing the badge off screen.
    @ScaledMetric(relativeTo: .caption) private var width = 180

    var body: some View {
        VStack(alignment: .center) {
            VisitedBadge()
                .frame(width: 300, height: 300)
                .scaleEffect(1.0 / 3.0)
                .frame(width: 100, height: 100)
            Text(name)
                .font(.caption)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: min(width, 300))
                .accessibility(label: Text("Badge for \(name)."))
        }
    }
}

struct StadBadge_Previews: PreviewProvider {
    static var previews: some View {
        StadBadge(name: "Preview Badge")
    }
}
