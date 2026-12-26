//
//  VisitedBadge.swift
//  Stadiums
//
//  Created by Casey Henderson on 21/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import SwiftUI


struct VisitedBadge: View {
        static let rotationCount = 3
        
        var badgeSymbols: some View {
            ForEach(0..<VisitedBadge.rotationCount, id: \.self) { i in
                RotatedBadgeSymbol(
                    angle: .degrees(Double(i) / Double(VisitedBadge.rotationCount)) * 360.0
                )
            }
            .opacity(0.5)
        }
        
        var body: some View {
            ZStack {
                VisitedBadgeBackground()
                
                GeometryReader { geometry in
                    self.badgeSymbols
                        .scaleEffect(1.0 / 4.0, anchor: .top)
                        .position(x: geometry.size.width / 2.0, y: (3.0 / 4.0) * geometry.size.height)
                }
            }
            .scaledToFit()
        }
}

struct VisitedBadge_Previews: PreviewProvider {
    static var previews: some View {
        VisitedBadge()
    }
}
