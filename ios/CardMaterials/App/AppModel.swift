import SwiftUI

/// The whole flow: choose a material, name the card, swipe to activate, done.
/// Nothing here leaves the device; the name is only ever drawn on the card.
@Observable
final class AppModel {
    enum Stage: Int {
        case choose, name, engrave, activate, active
    }

    static let nameLimit = 24

    private(set) var stage: Stage = .choose
    private(set) var finish: CardFinish = .graphite
    var name = ""

    @ObservationIgnored let controller = SilkCardController()

    init() {
        controller.onActivated = { [weak self] in
            self?.go(to: .active)
        }
        controller.onEngraved = { [weak self] in
            guard let self, self.stage == .engrave else { return }
            self.go(to: .activate)
        }
    }

    var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var firstName: String {
        trimmedName.split(separator: " ").first.map(String.init) ?? ""
    }

    /// The name as the card prints it. It is not shown while it is being typed;
    /// it forms on the card after Continue.
    var printedName: String {
        trimmedName.uppercased()
    }

    var canContinue: Bool { !trimmedName.isEmpty }

    var activeMessage: String {
        let lead = firstName.isEmpty ? "You\u{2019}re all set." : "You\u{2019}re all set, " + firstName + "."
        return lead + " Drag the card to turn it over, or tap to flip it."
    }

    /// Continue from the name step: the keyboard goes away and the name is made on the card.
    func confirmName() {
        guard stage == .name, canContinue else { return }
        go(to: .engrave)
    }

    func select(_ newFinish: CardFinish) {
        guard newFinish != finish else { return }
        Haptics.selection()
        withAnimation(.easeInOut(duration: 0.9)) {
            finish = newFinish
        }
        controller.setFinish(newFinish.rawValue)
    }

    func go(to newStage: Stage) {
        controller.isLocked = (newStage == .name || newStage == .engrave || newStage == .activate)
        switch newStage {
        case .choose, .name: controller.clearName()
        case .engrave: controller.beginEngrave(name: printedName)
        case .activate, .active: controller.showName(printedName)
        }
        controller.chargingEnabled = (newStage == .activate)
        if newStage != .active { controller.reset() }
        withAnimation(.spring(duration: 0.7, bounce: 0.12)) {
            stage = newStage
        }
    }

    func restart() {
        name = ""
        go(to: .choose)
    }
}
