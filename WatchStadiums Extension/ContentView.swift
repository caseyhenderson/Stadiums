//
//  ContentView.swift
//  WatchStadiums Extension
//
//  Created by Casey Henderson on 21/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import SwiftUI

struct ContentView: View {
    @Environment(UserData.self) private var userData

    var body: some View {
        NavigationStack {
            StadiumList()
                // Older versions of watchOS don't pass shared data on to a new screen, so do it here.
                .navigationDestination(for: Stadium.self) { WatchStadiumDetail(stadium: $0).environment(userData) }
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
            .environment(UserData())
    }
}


