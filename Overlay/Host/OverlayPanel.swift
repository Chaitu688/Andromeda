import SwiftUI
import CoreLocation

private let pauseInput = Notification.Name("AndromedaOverlayPauseInput")
private let resumeInput = Notification.Name("AndromedaOverlayResumeInput")
private let stopInput = Notification.Name("AndromedaOverlayStopInput")

private final class OverlaySession: ObservableObject {
    @Published var coordinate = CLLocationCoordinate2D(latitude: 0, longitude: 0)
    @Published var active = false
    @Published var message = "Connecting…"
    @Published var reset = UUID()
    private var generation: String?
    private var altitude = 0.0
    private let queue = DispatchQueue(label: "com.chaitu.andromeda.overlay.client")

    func refresh() {
        active = false
        reset = UUID()
        queue.async {
            let reply = OverlayClient.request(.init(operation: .status))
            DispatchQueue.main.async {
                guard let reply = reply, reply.ok, reply.overlayEnabled,
                      let token = reply.generation, let lat = reply.latitude,
                      let lon = reply.longitude else {
                    self.message = "Enable Float in Andromeda"
                    return
                }
                self.generation = token
                self.coordinate = .init(latitude: lat, longitude: lon)
                self.altitude = reply.altitude ?? 0
                self.message = "Release to pause · × to stop"
                self.active = true
            }
        }
    }

    func move(_ value: CLLocationCoordinate2D) {
        guard active, let token = generation else { return }
        coordinate = value
        let height = altitude
        queue.async {
            let reply = OverlayClient.request(.init(operation: .move, generation: token,
                                                    latitude: value.latitude,
                                                    longitude: value.longitude, altitude: height))
            if reply?.ok != true {
                DispatchQueue.main.async {
                    guard self.generation == token else { return }
                    self.active = false
                    self.reset = UUID()
                    self.message = "Disconnected · reopen Float"
                }
            }
        }
    }

    func pause() {
        active = false
        reset = UUID()
        guard let token = generation else { return }
        queue.async { _ = OverlayClient.request(.init(operation: .pause, generation: token)) }
    }

    func stop() {
        let token = generation
        pause()
        queue.async {
            if let token = token {
                _ = OverlayClient.request(.init(operation: .stop, generation: token))
            } else if let current = OverlayClient.request(.init(operation: .status)),
                      current.overlayEnabled, let token = current.generation {
                // Closing while the first status request is still arriving must also stop.
                _ = OverlayClient.request(.init(operation: .stop, generation: token))
            }
        }
    }
}

private struct OverlayPanel: View {
    @StateObject private var session = OverlaySession()

    var body: some View {
        VStack(spacing: 0) {
            Text(session.message)
                .font(.system(size: 10)).foregroundColor(.white.opacity(0.85))
                .frame(height: 20)
            JoystickView(isActive: $session.active, onMove: session.move,
                         currentCoordinate: $session.coordinate, pausesWhenSceneInactive: false)
                .id(session.reset)
                .frame(width: 250, height: 235)
        }
        .onAppear { session.refresh() }
        .onDisappear { session.pause() }
        .onReceive(NotificationCenter.default.publisher(for: pauseInput)) { _ in session.pause() }
        .onReceive(NotificationCenter.default.publisher(for: resumeInput)) { _ in session.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: stopInput)) { _ in session.stop() }
    }
}

@objc(AJOverlayFactory)
public final class OverlayFactory: NSObject {
    @objc public static func makeController() -> UIViewController {
        let controller = UIHostingController(rootView: OverlayPanel())
        controller.view.backgroundColor = .clear
        return controller
    }
    @objc public static func pause() {
        NotificationCenter.default.post(name: pauseInput, object: nil)
    }
    @objc public static func resume() {
        NotificationCenter.default.post(name: resumeInput, object: nil)
    }
    @objc public static func stop() {
        NotificationCenter.default.post(name: stopInput, object: nil)
    }
}
