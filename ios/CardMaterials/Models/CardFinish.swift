import SwiftUI

/// The three finishes. Raw values match the ids the Metal shader switches on.
enum CardFinish: Int, CaseIterable, Identifiable {
    case graphite = 0
    case ember = 1
    case jade = 2

    var id: Int { rawValue }

    var name: String {
        switch self {
        case .graphite: return "Graphite"
        case .ember: return "Ember"
        case .jade: return "Jade"
        }
    }

    var blurb: String {
        switch self {
        case .graphite: return "Brushed silver-grey, with a soft fold of light that travels as it turns."
        case .ember: return "Burnt orange satin, warming to apricot along the crease."
        case .jade: return "Deep teal that opens into mint where the light catches it."
        }
    }

    /// Light the card throws onto the dark stage behind it.
    var glow: Color {
        switch self {
        case .graphite: return Color(red: 0.59, green: 0.62, blue: 0.69)
        case .ember: return Color(red: 0.94, green: 0.38, blue: 0.12)
        case .jade: return Color(red: 0.08, green: 0.63, blue: 0.54)
        }
    }

    var glowStrength: Double {
        self == .graphite ? 0.20 : 0.26
    }

    /// Two stops for the picker swatch.
    var swatch: [Color] {
        switch self {
        case .graphite:
            return [Color(red: 0.86, green: 0.87, blue: 0.90), Color(red: 0.30, green: 0.32, blue: 0.36)]
        case .ember:
            return [Color(red: 1.00, green: 0.66, blue: 0.38), Color(red: 0.80, green: 0.22, blue: 0.04)]
        case .jade:
            return [Color(red: 0.50, green: 0.90, blue: 0.78), Color(red: 0.02, green: 0.38, blue: 0.34)]
        }
    }

    /// The card's core, seen as a sliver when it turns.
    var edge: Color {
        switch self {
        case .graphite: return Color(red: 0.62, green: 0.64, blue: 0.68)
        case .ember: return Color(red: 0.72, green: 0.24, blue: 0.06)
        case .jade: return Color(red: 0.04, green: 0.42, blue: 0.37)
        }
    }
}
