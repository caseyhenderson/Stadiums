//
//  ContentView.swift
//  WatchStadiums Extension
//
//  Created by Casey Henderson on 21/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        NavigationStack {
            StadiumList()
                .navigationDestination(for: Stadium.self) { WatchStadiumDetail(stadium: $0) }
        }
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView()
            .environment(UserData())
    }
}


