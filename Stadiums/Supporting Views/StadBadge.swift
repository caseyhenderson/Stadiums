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
    var body: some View {
        VStack(alignment: .center) {
            VisitedBadge()
                .frame(width: 300, height: 300)
                .scaleEffect(1.0 / 3.0)
                .frame(width: 100, height: 100)
            Text(name)
                .font(.caption)
                .accessibility(label: Text("Badge for \(name)."))
        }
    }
}

struct StadBadge_Previews: PreviewProvider {
    static var previews: some View {
        StadBadge(name: "Preview Badge")
    }
}
