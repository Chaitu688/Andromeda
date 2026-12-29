import Foundation

struct OverlayPosition: Equatable {
    let latitude: Double
    let longitude: Double
    let altitude: Double
}

/// Serial command owner, independent of UIKit and the private simulation API.
final class OverlayState {
    private var position: OverlayPosition?
    private var overlay = false
    private var generation: String?
    private let apply: (OverlayPosition) -> Void
    private let stopSimulation: () -> Void
    private let visibility: (Bool) -> Void
    private let now: () -> TimeInterval
    private var deadline: TimeInterval?

    init(apply: @escaping (OverlayPosition) -> Void, stop: @escaping () -> Void,
         visibility: @escaping (Bool) -> Void,
         now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.apply = apply
        self.stopSimulation = stop
        self.visibility = visibility
        self.now = now
    }

    private func reply(_ ok: Bool = true, _ message: String? = nil) -> OverlayReply {
        OverlayReply(ok: ok, message: message, overlayEnabled: overlay,
                     generation: generation, latitude: position?.latitude,
                     longitude: position?.longitude, altitude: position?.altitude,
                     timerRemaining: deadline.map { max(0, $0 - now()) } ?? 0)
    }

    func stop() {
        stopSimulation()
        overlay = false
        generation = nil
        position = nil
        deadline = nil
        visibility(false)
    }

    func expireIfNeeded() {
        if let deadline = deadline, now() >= deadline { stop() }
    }

    private func validDuration(_ duration: Double) -> Bool {
        duration.isFinite && (0...7200).contains(duration)
    }

    private func setDuration(_ duration: Double) {
        deadline = duration > 0 ? now() + duration : nil
    }

    private func setPosition(_ command: OverlayCommand) {
        let value = OverlayPosition(latitude: command.latitude!, longitude: command.longitude!,
                                    altitude: command.altitude!)
        apply(value)
        position = value
    }

    func handle(_ command: OverlayCommand) -> OverlayReply {
        expireIfNeeded()
        switch command.operation {
        case .status:
            return reply()
        case .stop:
            if let token = command.generation, token != generation {
                return reply(false, "Overlay session ended")
            }
            stop()
            return reply()
        case .hide:
            guard overlay, let current = generation, current == command.generation else {
                return reply(false, "Overlay session ended")
            }
            overlay = false
            generation = nil
            visibility(false)
            return reply()
        case .show:
            guard position != nil else { return reply(false, "No simulated location to resume") }
            if !overlay {
                overlay = true
                generation = UUID().uuidString
            }
            visibility(true)
            return reply()
        case .activate, .set:
            guard command.validLocation else { return reply(false, "Invalid location") }
            if let duration = command.duration, !validDuration(duration) {
                return reply(false, "Invalid timer duration")
            }
            overlay = command.operation == .activate
            generation = overlay ? UUID().uuidString : nil
            setPosition(command)
            if let duration = command.duration { setDuration(duration) }
            visibility(overlay)
            return reply()
        case .move, .pause:
            guard overlay, let current = generation, current == command.generation else {
                return reply(false, "Overlay session ended")
            }
            if command.operation == .move {
                guard command.validLocation else { return reply(false, "Invalid location") }
                setPosition(command)
            }
            // Only explicit coordinate updates move the location. Pausing, losing a
            // connection, or stopping the UI timer therefore holds the last position.
            return reply()
        case .timer:
            guard let duration = command.duration, validDuration(duration) else {
                return reply(false, "Invalid timer duration")
            }
            setDuration(duration)
            return reply()
        }
    }
}
