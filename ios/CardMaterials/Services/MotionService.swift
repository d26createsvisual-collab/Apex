import CoreMotion
import Foundation

/// Turns device attitude into a small tilt offset for the card.
///
/// Reference-counted so several cards can share one CoreMotion stream. The value is
/// polled once per frame by `CardController`, so nothing here needs to be observable.
/// On the simulator device motion is unavailable and `tilt` simply stays at zero.
final class MotionService {
    static let shared = MotionService()

    /// Degrees to add to the card's (yaw, pitch).
    private(set) var tilt: CGSize = .zero

    private let manager = CMMotionManager()
    private var clients = 0
    private var reference: (roll: Double, pitch: Double)?

    private let maxRadians = 0.4
    private let degreesPerRadian = 26.0

    private init() {}

    func start() {
        clients += 1
        guard clients == 1, manager.isDeviceMotionAvailable else { return }
        reference = nil
        manager.deviceMotionUpdateInterval = 1.0 / 60.0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let attitude = motion?.attitude else { return }
            self.update(roll: attitude.roll, pitch: attitude.pitch)
        }
    }

    func stop() {
        clients = max(0, clients - 1)
        guard clients == 0 else { return }
        manager.stopDeviceMotionUpdates()
        tilt = .zero
    }

    private func update(roll: Double, pitch: Double) {
        var ref = reference ?? (roll: roll, pitch: pitch)
        // Let the neutral pose drift towards how the phone is being held,
        // so the card re-centres instead of staying skewed.
        ref.roll += (roll - ref.roll) * 0.012
        ref.pitch += (pitch - ref.pitch) * 0.012
        reference = ref

        let dRoll = min(max(roll - ref.roll, -maxRadians), maxRadians)
        let dPitch = min(max(pitch - ref.pitch, -maxRadians), maxRadians)
        let target = CGSize(width: dRoll * degreesPerRadian, height: -dPitch * degreesPerRadian)

        // Low-pass filter to take the jitter out of the sensor.
        tilt.width += (target.width - tilt.width) * 0.18
        tilt.height += (target.height - tilt.height) * 0.18
    }
}
