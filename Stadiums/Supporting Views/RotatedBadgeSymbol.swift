//
//  RotatedBadgeSymbol.swift
//  Stadiums
//
//  Created by Casey Henderson on 07/05/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import SwiftUI

struct RotatedBadgeSymbol: View {
    let angle: Angle
    
    var body: some View {
        VisitedBadgeSymbol()
        .padding(-60)
        .rotationEffect(angle, anchor: .bottom)
    }
}

struct RotatedBadgeSymbol_Previews: PreviewProvider {
    static var previews: some View {
        RotatedBadgeSymbol(angle: .init(degrees: 5))
    }
}
