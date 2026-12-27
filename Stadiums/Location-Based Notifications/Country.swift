//
//  Country.swift
//  Stadiums
//
//  Created by Casey Henderson on 22/06/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
// The work's done by CountryMap: this is the swift file containing the actual view displaying the national map.

import SwiftUI

struct Country: View {
    @Environment(UserData.self) private var userData
    var open: (Stadium) -> Void

    // view that brings in CountryMap
    var body: some View {
        CountryMap(grounds: userData.mapGrounds, open: open)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .edgesIgnoringSafeArea(.all)
            // change if needed to .top
    }
    // needed to separate Country and CountryMap, otherwise map would not pre-populate with the pins showing the stadiums.
}

struct Country_Previews: PreviewProvider {
    static var previews: some View {
        Country { _ in }.environment(UserData())
    }
}
