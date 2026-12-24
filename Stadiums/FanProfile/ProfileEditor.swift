//
//  ProfileEditor.swift
//  Stadiums
//
//  Created by Casey Henderson on 21/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import SwiftUI
struct Club: Hashable, Identifiable {
    let id: String
    let name: String

    static let `default` = Club(id: "arsenal", name: "Arsenal")

    /// The clubs in the stadium data, in alphabetical order.
    static func all(in stadiums: [Stadium]) -> [Club] {
        stadiums
            .filter { $0.category != .international }
            .map { Club(id: $0.clubID, name: shortName($0.club)) }
            .sorted { $0.name < $1.name }
    }

    /// "Everton F.C." becomes "Everton".
    private static func shortName(_ name: String) -> String {
        for ending in [" A.F.C.", " F.C.", " F.C"] where name.hasSuffix(ending) {
            return String(name.dropLast(ending.count))
        }
        return name
    }
}

/// Saves the favourite club by its ID.
///
/// Version 2.0 and earlier saved a short name, such as "Wolves", under "clubFav". That is converted once.
struct FavouriteClubStorage {
    static let key = "favouriteClubID"
    static let oldKey = "clubFav"

    var defaults: UserDefaults = .standard

    func load(from stadiums: [Stadium] = stadiumData) -> Club {
        guard let id = savedID() else { return .default }
        if let club = Club.all(in: stadiums).first(where: { $0.id == id }) { return club }
        // Older versions offered some clubs that have since left the data. Fans of those keep their choice.
        if let name = Self.formerClubs[id] { return Club(id: id, name: name) }
        return .default
    }

    func save(_ club: Club) {
        defaults.set(club.id, forKey: Self.key)
    }

    private func savedID() -> String? {
        if let id = defaults.string(forKey: Self.key) { return id }
        guard let oldName = defaults.string(forKey: Self.oldKey), let id = Self.oldNames[oldName] else { return nil }
        defaults.set(id, forKey: Self.key)
        return id
    }

    private static let formerClubs = [
        "barrow": "Barrow",
        "carlisle-united": "Carlisle United",
        "forest-green-rovers": "Forest Green Rovers",
        "harrogate-town": "Harrogate Town",
        "morecambe": "Morecambe",
        "oldham-athletic": "Oldham Athletic",
        "rochdale": "Rochdale",
        "scunthorpe-united": "Scunthorpe United",
        "southend-united": "Southend United",
    ]

    /// Every short name earlier versions could save. This list is fixed.
    static let oldNames = [
        "Arsenal": "arsenal",
        "Aston Villa": "aston-villa",
        "Brighton": "brighton-and-hove-albion",
        "Burnley": "burnley",
        "Chelsea": "chelsea",
        "Crystal Palace": "crystal-palace",
        "Everton": "everton",
        "Fulham": "fulham",
        "Leeds United": "leeds-united",
        "Leicester City": "leicester-city",
        "Liverpool": "liverpool",
        "Manchester City": "manchester-city",
        "Manchester United": "manchester-united",
        "Newcastle United": "newcastle-united",
        "Sheffield United": "sheffield-united",
        "Southampton": "southampton",
        "Tottenham Hotspur": "tottenham-hotspur",
        "West Brom": "west-bromwich-albion",
        "West Ham": "west-ham-united",
        "Wolves": "wolverhampton-wanderers",
        "Barnsley": "barnsley",
        "Birmingham": "birmingham-city",
        "Blackburn Rovers": "blackburn-rovers",
        "Bournemouth": "afc-bournemouth",
        "Brentford": "brentford",
        "Bristol City": "bristol-city",
        "Cardiff": "cardiff-city",
        "Coventry": "coventry-city",
        "Derby County": "derby-county",
        "Huddersfield Town": "huddersfield-town",
        "Luton": "luton-town",
        "Middlesbrough": "middlesbrough",
        "Millwall": "millwall",
        "Norwich City": "norwich-city",
        "Nottingham Forest": "nottingham-forest",
        "Preston North End": "preston-north-end",
        "QPR": "queens-park-rangers",
        "Reading": "reading",
        "Rotherham": "rotherham-united",
        "Sheffield Wednesday": "sheffield-wednesday",
        "Stoke City": "stoke-city",
        "Swansea City": "swansea-city",
        "Watford": "watford",
        "Wycombe Wanderers": "wycombe-wanderers",
        "Accrington Stanley": "accrington-stanley",
        "AFC Wimbledon": "afc-wimbledon",
        "Blackpool": "blackpool",
        "Bristol Rovers": "bristol-rovers",
        "Burton Albion": "burton-albion",
        "Charlton Athletic": "charlton-athletic",
        "Crewe Alexandra": "crewe-alexandra",
        "Doncaster Rovers": "doncaster-rovers",
        "Fleetwood Town": "fleetwood-town",
        "Gillingham": "gillingham",
        "Hull City": "hull-city",
        "Ipswich Town": "ipswich-town",
        "Lincoln City": "lincoln-city",
        "MK Dons": "milton-keynes-dons",
        "Northampton Town": "northampton-town",
        "Oxford United": "oxford-united",
        "Peterborough": "peterborough-united",
        "Plymouth Argyle": "plymouth-argyle",
        "Portsmouth": "portsmouth",
        "Rochdale": "rochdale",
        "Shrewsbury": "shrewsbury-town",
        "Sunderland": "sunderland",
        "Swindon": "swindon-town",
        "Wigan": "wigan-athletic",
        "Barrow": "barrow",
        "Bolton": "bolton-wanderers",
        "Bradford City": "bradford-city",
        "Cambridge United": "cambridge-united",
        "Carlisle United": "carlisle-united",
        "Cheltenham Town": "cheltenham-town",
        "Colchester United": "colchester-united",
        "Crawley Town": "crawley-town",
        "Exeter City": "exeter-city",
        "Forest Green Rovers": "forest-green-rovers",
        "Grimsby": "grimsby-town",
        "Harrogate Town": "harrogate-town",
        "Leyton Orient": "leyton-orient",
        "Mansfield Town": "mansfield-town",
        "Morecambe": "morecambe",
        "Newport County": "newport-county",
        "Oldham": "oldham-athletic",
        "Port Vale": "port-vale",
        "Salford": "salford-city",
        "Scunthorpe": "scunthorpe-united",
        "Southend United": "southend-united",
        "Tranmere": "tranmere-rovers",
        "Walsall": "walsall",
    ]
}

struct ProfileEditor: View {
    @Binding var profile: Profile
    @Binding var club: Club
    @EnvironmentObject private var userData: UserData

    /// Includes the saved club even if it has left the data, so opening the editor can't change it.
    private var clubs: [Club] {
        let clubs = Club.all(in: userData.stadiums)
        let saved = FavouriteClubStorage().load(from: userData.stadiums)
        return clubs.contains(saved) ? clubs : clubs + [saved]
    }

//    var dateRange: ClosedRange<Date> {
//        let min = Calendar.current.date(byAdding: .year, value: -1, to: profile.goalDate)!
//        let max = Calendar.current.date(byAdding: .year, value: 1, to: profile.goalDate)!
//        return min...max
//    }
    
    var body: some View {
        List {
            Text("Fav Club: \(club.name)")
            // now: somehow pass this to the other view
            HStack {
                Text("Username").bold()
                Divider()
                TextField("Username", text: $profile.fanname)
            }
            
            Toggle(isOn: $profile.notificationPreference) {
                Text("Enable Notifications")
            }
            VStack(alignment: .leading, spacing: 20) {
                Text("Favourite Club").bold()

                Picker("", selection: $club) {
                    ForEach(clubs) { club in
                        Text(club.name).tag(club)
                    }
                }
                .pickerStyle(WheelPickerStyle())
            }
            .padding(.top)
            
//            VStack(alignment: .leading, spacing: 20) {
//                Text("Goal Date").bold()
//                DatePicker(
//                    "Goal Date",
//                    selection: $profile.goalDate,
//                    in: dateRange,
//                    displayedComponents: .date)
//            }
            .padding(.top)
        }
    }
}
struct ProfileEditor_Previews: PreviewProvider {
    static var previews: some View {
        ProfileEditor(profile: .constant(.default), club: .constant(.default)).environmentObject(UserData())
    }
}

