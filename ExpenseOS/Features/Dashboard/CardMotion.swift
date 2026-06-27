import CoreMotion
import Observation

/// Publishes device attitude (roll/pitch), normalised to roughly -1...1, so the
/// holographic card sheen can react to how the phone is held — the gyroscope tilt
/// effect Wise / Revolut / Apple Card use to make a card feel physical.
///
/// On the simulator `isDeviceMotionAvailable` is false, so values stay at 0 and the
/// foil still animates via its time uniform — the card degrades gracefully.
@MainActor
@Observable
final class CardMotion {
    private let manager = CMMotionManager()

    /// Left/right tilt, clamped to -1...1 (a quarter-turn maps to the full range).
    private(set) var roll: Double = 0
    /// Forward/back tilt, clamped to -1...1.
    private(set) var pitch: Double = 0

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 30.0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let motion else { return }
            let quarter = Double.pi / 4
            let roll = max(-1, min(1, motion.attitude.roll / quarter))
            let pitch = max(-1, min(1, motion.attitude.pitch / quarter))
            // Updates are delivered on the main queue, so we're already on the main actor.
            MainActor.assumeIsolated {
                self?.roll = roll
                self?.pitch = pitch
            }
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
    }
}
