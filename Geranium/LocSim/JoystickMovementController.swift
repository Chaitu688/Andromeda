import Foundation
import Combine
import CoreLocation

/// Owned by a host rather than by the gesture. Call on the main thread.
/// This controller does not keep an ordinary application alive in the background.
final class JoystickMovementController: ObservableObject {
    private var timer: Timer?
    private var lastTick: TimeInterval = 0
    private var input = (x: 0.0, y: 0.0)
    private var coordinate = JoystickMovement.Coordinate(latitude: 0, longitude: 0)
    private var onMove: ((CLLocationCoordinate2D) -> Void)?
    var speed: Double = 1.4

    func updateInput(x: Double, y: Double, startingAt initial: CLLocationCoordinate2D,
                     onMove: @escaping (CLLocationCoordinate2D) -> Void) {
        guard x.isFinite, y.isFinite,
              CLLocationCoordinate2DIsValid(initial) else {
            pause()
            return
        }
        input = (x, y)
        self.onMove = onMove
        guard hypot(x, y) > 0 else {
            pause()
            return
        }
        guard timer == nil else { return }
        synchronize(with: initial)
        lastTick = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: 0.3, repeats: true) { [weak self] _ in
            self?.tick()
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    func synchronize(with value: CLLocationCoordinate2D) {
        guard CLLocationCoordinate2DIsValid(value) else { return }
        coordinate = .init(latitude: value.latitude, longitude: value.longitude)
    }

    func pause() {
        timer?.invalidate()
        timer = nil
        input = (0, 0)
        onMove = nil
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = now - lastTick
        lastTick = now
        // Never replay a long suspended interval as a sudden jump.
        guard elapsed > 0, elapsed <= 1 else {
            pause()
            return
        }
        coordinate = JoystickMovement.advance(coordinate, x: input.x, y: input.y,
                                              speed: speed, elapsed: elapsed)
        onMove?(.init(latitude: coordinate.latitude, longitude: coordinate.longitude))
    }

    deinit { timer?.invalidate() }
}
