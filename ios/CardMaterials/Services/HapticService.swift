import UIKit

/// Central place for the app's haptic vocabulary, so every "flip" feels the same.
enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let selectionGenerator = UISelectionFeedbackGenerator()
    private static let notification = UINotificationFeedbackGenerator()

    /// Light tap for buttons.
    static func tap() {
        light.impactOccurred(intensity: 0.7)
    }

    /// Crisp tick as the card passes edge-on and shows its other face.
    static func flip() {
        rigid.impactOccurred(intensity: 0.75)
        soft.prepare()
    }

    /// Soft thud as the card lands in its resting position.
    static func snap() {
        soft.impactOccurred(intensity: 0.85)
    }

    /// Tick for moving between discrete options (finishes, carousel pages).
    static func selection() {
        selectionGenerator.selectionChanged()
        selectionGenerator.prepare()
    }

    static func success() {
        notification.notificationOccurred(.success)
    }

    static func warning() {
        notification.notificationOccurred(.warning)
    }

    /// Wake the Taptic Engine ahead of an interaction to avoid first-hit latency.
    static func prepare() {
        light.prepare()
        soft.prepare()
        rigid.prepare()
    }
}
