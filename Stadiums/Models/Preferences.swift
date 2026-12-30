import Foundation

/// How distances are shown. The app always works in miles, and changes them only to show them.
enum DistanceUnit: String, CaseIterable {
    case miles, kilometres

    /// Miles in the UK and US, unless someone chooses otherwise.
    static var usual: DistanceUnit { Locale.current.measurementSystem == .metric ? .kilometres : .miles }

    var name: String { self == .miles ? "Miles" : "Kilometres" }
    private var unit: UnitLength { self == .miles ? .miles : .kilometers }

    func value(of distance: Measurement<UnitLength>) -> Double { distance.converted(to: unit).value }

    /// Such as "29 miles" or "47 kilometres".
    func text(_ distance: Measurement<UnitLength>, decimals: Int = 0) -> String {
        distance.converted(to: unit).formatted(.measurement(width: .wide, usage: .asProvided,
                                                            numberFormatStyle: .number.precision(.fractionLength(0...decimals))))
    }

    func text(miles: Int) -> String { text(Measurement(value: Double(miles), unit: .miles)) }
}

/// How someone usually gets to a match. Directions open with it chosen.
enum Transport: String, CaseIterable {
    case train = "Train", car = "Car", coach = "Coach"
}

/// How much the iPhone taps back.
enum Touch: Int, CaseIterable, Comparable {
    case off, standard, more

    var name: String {
        switch self {
        case .off: "Off"
        case .standard: "Standard"
        case .more: "More"
        }
    }

    static func < (one: Touch, other: Touch) -> Bool { one.rawValue < other.rawValue }
}
