//
//  ProfileEditor.swift
//  Stadiums
//
//  Created by Casey Henderson on 21/07/2020.
//  Copyright © 2020 Casey Henderson. All rights reserved.
//

import SwiftUI
import Combine
enum Club: String, CaseIterable {
    case arsenal = "Arsenal"
    case AVilla = "Aston Villa"
    case brighton = "Brighton"
    case burnley = "Burnley"
    case chelsea = "Chelsea"
    case crystal = "Crystal Palace"
    case everton = "Everton"
    case fulham = "Fulham"
    case leeds = "Leeds United"
    case leicester = "Leicester City"
    case liverpool = "Liverpool"
    case mancity = "Manchester City"
    case manu = "Manchester United"
    case newc = "Newcastle United"
    case sheffu = "Sheffield United"
    case southampton = "Southampton"
    case spurs = "Tottenham Hotspur"
    case wba = "West Brom"
    case whu = "West Ham"
    case wolves = "Wolves"
    case barnsley = "Barnsley"
    case brum = "Birmingham"
    case blackburn = "Blackburn Rovers"
    case bournemouth = "Bournemouth"
    case brentford = "Brentford"
    case bristolc = "Bristol City"
    case cardiff = "Cardiff"
    case cov = "Coventry"
    case derby = "Derby County"
    case hudds = "Huddersfield Town"
    case luton = "Luton"
    case midds = "Middlesbrough"
    case millwall = "Millwall"
    case norwich = "Norwich City"
    case forest = "Nottingham Forest"
    case pne = "Preston North End"
    case qpr = "QPR"
    case reading = "Reading"
    case rot = "Rotherham"
    case wednesday = "Sheffield Wednesday"
    case stoke = "Stoke City"
    case swansea = "Swansea City"
    case watford = "Watford"
    case wycombe = "Wycombe Wanderers"
    case acc = "Accrington Stanley"
    case wimbledon = "AFC Wimbledon"
    case blackpool = "Blackpool"
    case brovers = "Bristol Rovers"
    case burton = "Burton Albion"
    case charlton = "Charlton Athletic"
    case crewe = "Crewe Alexandra"
    case doncaster = "Doncaster Rovers"
    case fleetwood = "Fleetwood Town"
    case gill = "Gillingham"
    case hull = "Hull City"
    case ipswich = "Ipswich Town"
    case lincoln = "Lincoln City"
    case mk = "MK Dons"
    case northampton = "Northampton Town"
    case oxford = "Oxford United"
    case pete = "Peterborough"
    case plymouth = "Plymouth Argyle"
    case portsmouth = "Portsmouth"
    case rochdale = "Rochdale"
    case shrewsbury = "Shrewsbury"
    case sunderland = "Sunderland"
    case swindon = "Swindon"
    case wigan = "Wigan"
    case barrow = "Barrow"
    case bolton = "Bolton"
    case bradford = "Bradford City"
    case cambridge = "Cambridge United"
    case carlisle = "Carlisle United"
    case cheltenham = "Cheltenham Town"
    case colchester = "Colchester United"
    case crawley = "Crawley Town"
    case exeter = "Exeter City"
    case forestg = "Forest Green Rovers"
    case grim = "Grimsby"
    case harrogate = "Harrogate Town"
    case leyton = "Leyton Orient"
//    case macc = "Macclesfield Town"
    // relegated to conf
    case mans = "Mansfield Town"
    case morecambe = "Morecambe"
    case newport = "Newport County"
    case oldham = "Oldham"
    case vale = "Port Vale"
    case salford = "Salford"
    case scunny = "Scunthorpe"
    case southend = "Southend United"
    case tranmere = "Tranmere"
    case walsall = "Walsall"
    // either clubs or leagues idk
    //  also clubs for multiple stad visits
    
}
struct ProfileEditor: View {
    @Binding var profile: Profile
    @ObservedObject var settingsStore: SettingsStore = SettingsStore()
    @State var clubIndex = 1
    @State var clubFav: [Club] = [.arsenal, .AVilla, .brighton, .burnley, .chelsea, .crystal, .everton, .fulham, .leeds, .leicester, .liverpool, .mancity, .manu, .newc, .sheffu, .southampton, .spurs, .wba, .whu, .wolves, .barnsley, .brum, .blackburn, .bournemouth, .brentford, .bristolc, .cardiff, .cov, .derby, .hudds, .luton, .midds, .millwall, .norwich, .forest, .pne, .qpr, .reading, .rot, .wednesday, .stoke, .swansea, .watford, .wycombe, .acc, .wimbledon, .blackpool, .brovers, .burton, .charlton, .crewe, .doncaster, .fleetwood, .gill, .hull, .ipswich, .lincoln, .mk, .northampton, .oxford, .pete, .plymouth, .portsmouth, .rochdale, .shrewsbury, .sunderland, .swindon, .wigan, .barrow, .bolton, .bradford, .cambridge, .carlisle, .cheltenham, .colchester, .crawley, .exeter, .forestg, .grim, .harrogate, .leyton, .mans, .morecambe, .newport, .oldham, .vale, .salford, .scunny, .southend, .tranmere, .walsall]
    
//    var dateRange: ClosedRange<Date> {
//        let min = Calendar.current.date(byAdding: .year, value: -1, to: profile.goalDate)!
//        let max = Calendar.current.date(byAdding: .year, value: 1, to: profile.goalDate)!
//        return min...max
//    }
    
    var body: some View {
        List {
            Text("Fav Club: \(self.settingsStore.clubFav.rawValue)")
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

                Picker("", selection: self.$settingsStore.clubFav) {
                    ForEach(self.clubFav, id: \.self) { Fav in
                        Text(Fav.rawValue).tag(Fav)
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
final class SettingsStore: ObservableObject {
    let favClub = PassthroughSubject<Void, Never>()
    var clubFav: Club = UserDefaults.clubFav {
        willSet {
            UserDefaults.clubFav = newValue
            print(UserDefaults.clubFav)
            favClub.send()
        }
    }
}
extension UserDefaults {
    private struct Keys {
        static let clubFav = "clubFav"
    }
    static var clubFav: Club {
        get {
            if let value = UserDefaults.standard.object(forKey: Keys.clubFav) as? String {
                // An unknown club stays saved, but shows as the default.
                return Club(rawValue: value) ?? .arsenal
            }
            else {
                return .arsenal
            }
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: Keys.clubFav)
        }
    }
}
struct ProfileEditor_Previews: PreviewProvider {
    static var previews: some View {
        ProfileEditor(profile: .constant(.default))
    }
}

