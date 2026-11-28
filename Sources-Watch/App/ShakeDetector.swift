import CoreMotion
import Foundation

/// Turns a deliberate wrist flick into a refresh request. Accelerometer updates
/// run only while the app is frontmost (started/stopped by the view), and a
/// debounce makes one shake mean one refresh — the whole point is that data is
/// pulled only when the user asks.
@MainActor
final class ShakeDetector {
    private let manager = CMMotionManager()
    private var lastShake = Date.distantPast

    /// A shake reads as a clear spike above gravity's steady ~1 g.
    private static let threshold = 2.4
    /// Ignore the echoes of the same shake.
    private static let debounce: TimeInterval = 2

    func start(onShake: @escaping @MainActor () -> Void) {
        guard manager.isAccelerometerAvailable, !manager.isAccelerometerActive else { return }
        manager.accelerometerUpdateInterval = 1.0 / 30.0
        manager.startAccelerometerUpdates(to: .main) { [weak self] data, _ in
            guard let acceleration = data?.acceleration else { return }
            let magnitude = (acceleration.x * acceleration.x
                + acceleration.y * acceleration.y
                + acceleration.z * acceleration.z).squareRoot()
            guard magnitude > Self.threshold else { return }
            // The handler runs on the main queue — we asked for it above.
            MainActor.assumeIsolated {
                self?.fire(onShake)
            }
        }
    }

    func stop() {
        manager.stopAccelerometerUpdates()
    }

    private func fire(_ action: @MainActor () -> Void) {
        let now = Date()
        guard now.timeIntervalSince(lastShake) > Self.debounce else { return }
        lastShake = now
        action()
    }
}
