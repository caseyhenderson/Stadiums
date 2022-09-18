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
        StadiumList { WatchStadiumDetail(stadium: $0) }
            .environmentObject(UserData())
    }
}

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        StadiumList { WatchStadiumDetail(stadium: $0) }
            .environmentObject(UserData())
    }
}


