import UIKit

/// Drives the card: rotation springs, drag, idle float, the wash between finishes,
/// and the swipe-to-activate charge with everything that follows it.
///
/// It is a small simulation stepped once per display frame (from the card's
/// `TimelineView`), not a set of SwiftUI animations. That lets the finger's velocity
/// carry into a flip, lets the shader's clock speed up while the card charges, and
/// puts each haptic on the exact frame it belongs to.
final class SilkCardController {

    /// Everything the card needs to draw one frame.
    struct Pose {
        var yaw: Double          // degrees about the vertical axis; 0 = front, 180 = back
        var pitch: Double        // degrees about the horizontal axis
        var lift: Double         // vertical float, in points for a 320pt card
        var scale: Double
        var time: Double         // shader clock, seconds
        var from: Double         // finish id being left
        var to: Double           // finish id arriving
        var progress: Double     // 0...1 wash between them
        var charge: Double       // 0...1 swipe-to-activate
        var flash: Double        // 0...1 white-out at the moment of activation
        var ripple: Double       // 0...1 ring running out from the chip
        var chipGlow: Double
        /// Seconds into the name engraving; `.infinity` once the name is printed; negative when there is no name.
        var engraveTime: Double
        /// Seconds into the card-number reveal; `.infinity` once revealed; -1 while it is still dots.
        var numberTime: Double
    }


    // MARK: Inputs from the app

    /// Locked cards face the front and ignore touch (name and activate steps).
    var isLocked = false {
        didSet {
            guard isLocked else { return }
            dragOrigin = nil
            targetYaw = (yaw / 360).rounded() * 360
        }
    }

    /// Whether holding does anything.
    var chargingEnabled = false {
        didSet { if !chargingEnabled { swipeProgress = nil; finishesItself = false } }
    }

    /// Where the thumb is on the swipe track, 0...1, while it is being dragged; nil otherwise.
    var swipeProgress: Double?

    /// Carries the charge to the end without a drag (the accessibility action).
    var finishesItself = false

    /// Called once, on the main queue, when the charge completes.
    var onActivated: (() -> Void)?

    /// Called on the main queue when the name has finished forming on the card.
    var onEngraved: (() -> Void)?

    /// The name as printed, if there is one. Read by the card each frame.
    private(set) var engraving: NameEngraving?

    /// The card number while its hidden digits are being made, after activation.
    private(set) var numberReveal: NameEngraving?

    private(set) var charge: Double = 0
    private(set) var isActivated = false

    // MARK: State

    private var yaw: Double = 0
    private var pitch: Double = 0
    private var yawVelocity: Double = 0
    private var pitchVelocity: Double = 0
    private var targetYaw: Double = 0

    private var dragOrigin: (yaw: Double, pitch: Double)?
    private var floatStrength: Double = 1
    private var lastTime: TimeInterval?
    private var shaderTime: Double = 0
    private var showsFront = true

    private var fromFinish = 0
    private var toFinish = 0
    private var washElapsed: Double?
    private var celebrateElapsed: Double?
    private var lastTick: Double = 0
    private var revealElapsed: Double?
    private var numberShown = false
    private var engraveElapsed: Double?
    private var lettersLanded = 0
    private var zoom: Double = 0

    // MARK: Tuning

    private let stiffness = 125.0
    private let damping = 14.8
    private let yawPerPoint = 0.6
    private let pitchPerPoint = 0.4
    private let pitchLimit = 38.0
    private let washSeconds = 1.5

    // MARK: Commands

    func setFinish(_ id: Int, animated: Bool = true) {
        guard id != toFinish else { return }
        if animated {
            fromFinish = toFinish
            toFinish = id
            washElapsed = 0
            yawVelocity += 90          // a small nudge, as if the new finish landed on it
        } else {
            fromFinish = id
            toFinish = id
            washElapsed = nil
        }
    }

    /// Start the cinematic: dust gathers and settles into the name, letter by letter.
    func beginEngrave(name: String) {
        let next = NameEngraving(name: name, withMotes: true)
        engraving = next
        lettersLanded = 0
        if next.motes.isEmpty || UIAccessibility.isReduceMotionEnabled {
            engraveElapsed = nil
            DispatchQueue.main.async { [weak self] in self?.onEngraved?() }
        } else {
            engraveElapsed = 0
        }
    }

    /// Print the name with no ceremony (used when returning to a step that already has it).
    func showName(_ name: String) {
        if engraving?.name != name {
            engraving = NameEngraving(name: name, withMotes: false)
        }
        engraveElapsed = nil
    }

    func clearName() {
        engraving = nil
        engraveElapsed = nil
    }

    func flip() {
        guard !isLocked else { return }
        targetYaw = nearestRest(to: targetYaw) + 180
        yawVelocity += 260
    }

    /// Back to a fresh, uncharged card facing front.
    func reset() {
        isActivated = false
        numberReveal = nil
        revealElapsed = nil
        numberShown = false
        swipeProgress = nil
        finishesItself = false
        charge = 0
        celebrateElapsed = nil
        targetYaw = (yaw / 360).rounded() * 360
    }

    // MARK: Drag

    func drag(translation: CGSize) {
        guard !isLocked else { return }
        if dragOrigin == nil {
            dragOrigin = (yaw, pitch)
            yawVelocity = 0
            pitchVelocity = 0
        }
        guard let origin = dragOrigin else { return }
        yaw = origin.yaw + Double(translation.width) * yawPerPoint
        let raw = origin.pitch - Double(translation.height) * pitchPerPoint
        pitch = pitchLimit * tanh(raw / pitchLimit)
    }

    func endDrag(velocity: CGSize) {
        guard dragOrigin != nil else { return }
        dragOrigin = nil
        yawVelocity = clamp(Double(velocity.width) * yawPerPoint, 1400)
        pitchVelocity = clamp(-Double(velocity.height) * pitchPerPoint, 500)
        let projected = yaw + yawVelocity * 0.2
        let nearest = nearestRest(to: yaw)
        targetYaw = min(max(nearestRest(to: projected), nearest - 360), nearest + 360)
    }

    // MARK: Frame step

    /// Advance to `time` and return the pose to draw. Call once per frame.
    func step(at time: TimeInterval, floats: Bool, tilt: CGSize) -> Pose {
        let dt = min(max(time - (lastTime ?? time), 0), 1.0 / 20.0)
        lastTime = time
        let isDragging = dragOrigin != nil

        if !isDragging, dt > 0 { integrate(dt) }

        let celebrating = (celebrateElapsed ?? 10) < 1.2
        let front = cos(yaw * .pi / 180) >= 0
        if front != showsFront {
            showsFront = front
            if !celebrating { Haptics.flip() }
        }

        stepCharge(dt)
        // The folds run faster the closer the card is to taking.
        shaderTime += dt * (1 + charge * 7)

        var progress = 0.0
        if let elapsed = washElapsed {
            let next = elapsed + dt
            if next >= washSeconds {
                washElapsed = nil
                fromFinish = toFinish
            } else {
                washElapsed = next
                let x = next / washSeconds
                progress = x * x * (3 - 2 * x)
            }
        }

        var pulse = 0.0
        var flash = 0.0
        var ripple = 0.0
        var chipGlow = charge * 0.7
        if let elapsed = celebrateElapsed {
            let next = elapsed + dt
            celebrateElapsed = next
            // No spin: the card takes one slow breath toward you and settles.
            let p = min(next / 1.55, 1)
            pulse = p < 0.29 ? sin(p / 0.29 * .pi / 2) : 0.5 + 0.5 * cos((p - 0.29) / 0.71 * .pi)
            let f = max(0, 1 - next / 1.1)
            flash = 0.9 * f * f
            let r = min(next / 1.5, 1)
            ripple = 1 - (1 - r) * (1 - r)
            let g = min(next / 2.2, 1)
            chipGlow = max(chipGlow, 1.6 + (0.22 - 1.6) * g)
        }

        var engraveTime = engraving == nil ? -1.0 : Double.infinity
        if let name = engraving, let elapsed = engraveElapsed {
            let next = elapsed + dt
            while lettersLanded < name.letters.count, next >= name.arrival(of: lettersLanded) {
                lettersLanded += 1
                Haptics.tap()
            }
            // The chip is the source: it glows for as long as grains are leaving it.
            let warm = min(next / NameEngraving.lead, 1)
            let cool = min(max((next - name.lastDeparture) / 0.6, 0), 1)
            chipGlow = max(chipGlow, 0.9 * warm * (1 - cool))
            if next >= name.total {
                engraveElapsed = nil
                DispatchQueue.main.async { [weak self] in self?.onEngraved?() }
            } else {
                engraveElapsed = next
                engraveTime = next
            }
        }
        var numberTime = numberShown ? Double.infinity : -1.0
        if let number = numberReveal, let elapsed = revealElapsed {
            let next = elapsed + dt
            if next >= number.total {
                revealElapsed = nil
                numberReveal = nil
                numberShown = true
                numberTime = .infinity
            } else {
                revealElapsed = next
                numberTime = next
            }
        }
        // The card comes a little closer while its name is made.
        zoom += ((engraveElapsed == nil ? 0 : 1) - zoom) * min(1, dt * 2.5)

        let floatGoal: Double = (isDragging || !floats) ? 0 : 1
        floatStrength += (floatGoal - floatStrength) * min(1, dt * 5)
        let f = floatStrength
        let tremble = sin(time * 47) * 0.35 * charge * charge

        return Pose(
            yaw: yaw + sin(time * 0.7) * 3.5 * f + Double(tilt.width) + tremble,
            pitch: pitch + cos(time * 0.9) * 2.2 * f + Double(tilt.height) + 7 * charge + 3 * pulse,
            lift: sin(time * 1.1) * 5 * f - 10 * charge,
            scale: 1 + 0.05 * charge + 0.07 * zoom + 0.06 * pulse,
            time: shaderTime,
            from: Double(fromFinish),
            to: Double(toFinish),
            progress: progress,
            charge: charge,
            flash: flash,
            ripple: ripple,
            chipGlow: chipGlow,
            engraveTime: engraveTime,
            numberTime: numberTime
        )
    }

    // MARK: Internals

    private func stepCharge(_ dt: Double) {
        if isActivated {
            charge = max(0, charge - dt * 1.4)
        } else if chargingEnabled, finishesItself {
            charge = min(1, charge + dt / 1.1)
            if charge >= 0.97 { activate() }
        } else if chargingEnabled, let thumb = swipeProgress {
            // The charge is the thumb: the light on the card sits wherever the swipe is.
            charge += (thumb - charge) * min(1, dt * 20)
            if abs(charge - lastTick) > 0.08 {
                lastTick = charge
                Haptics.selection()
            }
            if charge >= 0.97 { activate() }
        } else {
            // Let go early and it springs back.
            charge = max(0, charge - dt * 2.6)
            lastTick = charge
        }
    }

    private func activate() {
        isActivated = true
        charge = 1
        swipeProgress = nil
        finishesItself = false
        celebrateElapsed = 0
        // The powder returns: the hidden digits of the card number are made one by one.
        if UIAccessibility.isReduceMotionEnabled {
            numberShown = true
        } else {
            numberReveal = NameEngraving.cardNumber(withMotes: true)
            revealElapsed = -0.35
        }
        Haptics.success()
        DispatchQueue.main.async { [weak self] in
            self?.onActivated?()
        }
    }

    private func integrate(_ dt: Double) {
        let steps = max(1, Int((dt * 240).rounded(.up)))
        let h = dt / Double(steps)
        for _ in 0..<steps {
            yawVelocity += (-stiffness * (yaw - targetYaw) - damping * yawVelocity) * h
            yaw += yawVelocity * h
            pitchVelocity += (-stiffness * pitch - damping * pitchVelocity) * h
            pitch += pitchVelocity * h
        }
        if abs(yaw - targetYaw) < 0.05, abs(yawVelocity) < 1, abs(pitch) < 0.05, abs(pitchVelocity) < 1 {
            yaw = targetYaw
            pitch = 0
            yawVelocity = 0
            pitchVelocity = 0
        }
    }

    private func nearestRest(to angle: Double) -> Double {
        (angle / 180).rounded() * 180
    }

    private func clamp(_ value: Double, _ limit: Double) -> Double {
        min(max(value, -limit), limit)
    }
}
