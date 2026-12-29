import SwiftUI
import CoreLocation
import MapKit

private let preferencesChanged = Notification.Name("AndromedaOverlayPreferencesChanged")

private final class OverlayPreferences: ObservableObject {
    static let shared = OverlayPreferences()
    @Published var options = FloatingOptions.load(from: .standard) {
        didSet {
            options.save(to: .standard)
            NotificationCenter.default.post(name: preferencesChanged, object: nil)
        }
    }
    @Published var paused = false {
        didSet { NotificationCenter.default.post(name: preferencesChanged, object: nil) }
    }
    @Published var section = "teleport"
}

private final class OverlaySession: ObservableObject {
    @Published var coordinate = CLLocationCoordinate2D(latitude: 0, longitude: 0)
    @Published var active = false
    @Published var message = "Connecting…"
    @Published var reset = UUID()
    @Published var target: FloatingCoordinate?
    @Published var busy = false
    private var generation: String?
    private var altitude = 0.0
    private var revision = 0
    private let queue = DispatchQueue(label: "com.chaitu.andromeda.overlay.client")
    private var preferences: OverlayPreferences { .shared }

    func refresh() {
        revision += 1
        let request = revision
        active = false
        reset = UUID()
        queue.async {
            let reply = OverlayClient.request(.init(operation: .status))
            DispatchQueue.main.async {
                guard request == self.revision else { return }
                guard let reply = reply, reply.ok, reply.overlayEnabled,
                      let token = reply.generation, let lat = reply.latitude,
                      let lon = reply.longitude else {
                    self.generation = nil
                    self.message = "Enable Float in Andromeda"
                    return
                }
                if self.generation != token {
                    self.preferences.paused = false
                    self.target = nil
                }
                self.generation = token
                self.coordinate = .init(latitude: lat, longitude: lon)
                self.altitude = reply.altitude ?? 0
                self.message = "Release joystick to pause"
                self.active = !self.preferences.paused && self.preferences.options.joystickVisible
            }
        }
    }

    func move(_ value: CLLocationCoordinate2D) {
        guard active, !busy, !preferences.paused, preferences.options.joystickVisible,
              let token = generation else { return }
        coordinate = value
        let height = altitude
        let request = revision
        queue.async {
            let reply = OverlayClient.request(.init(operation: .move, generation: token,
                                                    latitude: value.latitude,
                                                    longitude: value.longitude, altitude: height))
            if reply?.ok != true {
                DispatchQueue.main.async {
                    guard self.generation == token, self.revision == request else { return }
                    self.active = false
                    self.reset = UUID()
                    self.message = "Disconnected · reopen Float"
                }
            }
        }
    }

    func pause() {
        revision += 1
        active = false
        reset = UUID()
        guard let token = generation else { return }
        queue.async { _ = OverlayClient.request(.init(operation: .pause, generation: token)) }
    }

    func resetInput() { reset = UUID() }

    func pasteCoordinates() {
        pause()
        let copied = UIPasteboard.general.string ?? ""
        target = CoordinateInput.parse(copied)
        message = target == nil ? "Copy a decimal latitude, longitude pair, then tap Paste." : "Coordinates ready"
        refreshAfterConfiguration()
    }

    private func refreshAfterConfiguration() {
        active = generation != nil && !preferences.paused && preferences.options.joystickVisible && !busy
    }

    var canTeleport: Bool { generation != nil && !busy }
    var readyToTeleport: Bool { target != nil && canTeleport }

    func teleport() {
        guard let point = target else { return }
        teleport(to: point)
    }

    func teleport(to point: FloatingCoordinate, completion: ((Bool) -> Void)? = nil) {
        guard let token = generation, !busy else {
            completion?(false)
            return
        }
        pause()
        busy = true
        let request = revision
        let height = altitude
        queue.async {
            let reply = OverlayClient.request(.init(operation: .move, generation: token,
                                                    latitude: point.latitude, longitude: point.longitude,
                                                    altitude: height))
            DispatchQueue.main.async {
                self.busy = false
                let succeeded = reply?.ok == true
                if request == self.revision {
                    self.message = succeeded ? "Teleported" : (reply?.message ?? "Could not reach location service")
                    if succeeded {
                        self.coordinate = .init(latitude: point.latitude, longitude: point.longitude)
                        self.reset = UUID()
                    }
                    self.refreshAfterConfiguration()
                }
                completion?(succeeded)
            }
        }
    }

}

private struct OverlayStick: View {
    @ObservedObject var session: OverlaySession
    @ObservedObject var preferences: OverlayPreferences
    var body: some View {
        let size = preferences.options.joystickSize
        JoystickView(isActive: $session.active, onMove: session.move,
                     currentCoordinate: $session.coordinate, pausesWhenSceneInactive: false,
                     compact: true, externalSpeed: preferences.options.speedKmh / 3.6)
            .id(session.reset)
            .frame(width: 140, height: 140)
            .scaleEffect(CGFloat(size / 140))
            .frame(width: CGFloat(size), height: CGFloat(size))
            .onAppear { session.refresh() }
            .onDisappear { session.pause() }
            .onChange(of: preferences.options.joystickSize) { _ in session.resetInput() }
    }
}

private struct OverlayMapCanvas: UIViewRepresentable {
    var coordinate: CLLocationCoordinate2D
    @Binding var selection: FloatingCoordinate?
    var recenterRequest: UUID

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.setRegion(MKCoordinateRegion(center: coordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)), animated: false)
        context.coordinator.current.title = "Simulated location"
        context.coordinator.current.coordinate = coordinate
        context.coordinator.destination.title = "Teleport destination"
        map.addAnnotation(context.coordinator.current)
        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = context.coordinator
        map.addGestureRecognizer(tap)
        map.accessibilityLabel = "Location map"
        map.accessibilityHint = "Tap a destination, then use Teleport here below the map."
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        coordinator.current.coordinate = coordinate
        if let point = selection {
            coordinator.destination.coordinate = CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude)
            if !map.annotations.contains(where: { $0 === coordinator.destination }) {
                map.addAnnotation(coordinator.destination)
            }
        } else {
            map.removeAnnotation(coordinator.destination)
        }
        if coordinator.lastRecenter != recenterRequest {
            coordinator.lastRecenter = recenterRequest
            map.setCenter(coordinate, animated: true)
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: OverlayMapCanvas
        var lastRecenter: UUID
        let current = MKPointAnnotation()
        let destination = MKPointAnnotation()

        init(_ parent: OverlayMapCanvas) {
            self.parent = parent
            lastRecenter = parent.recenterRequest
        }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard gesture.state == .ended, let map = gesture.view as? MKMapView else { return }
            let point = map.convert(gesture.location(in: map), toCoordinateFrom: map)
            guard CLLocationCoordinate2DIsValid(point) else { return }
            parent.selection = FloatingCoordinate(latitude: point.latitude, longitude: point.longitude)
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldRequireFailureOf otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            // Let the map's double-tap zoom finish without selecting a destination.
            (otherGestureRecognizer as? UITapGestureRecognizer)?.numberOfTapsRequired == 2
        }
    }
}

private struct OverlayMapPanel: View {
    @ObservedObject var session: OverlaySession
    @State private var selection: FloatingCoordinate?
    @State private var recenterRequest = UUID()
    @State private var attemptedTeleport = false

    private var current: FloatingCoordinate {
        FloatingCoordinate(latitude: session.coordinate.latitude, longitude: session.coordinate.longitude)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            OverlayMapCanvas(coordinate: session.coordinate, selection: $selection,
                             recenterRequest: recenterRequest)
            .frame(height: 240).cornerRadius(10)
            Text(selection == nil ? "Tap the map to choose a destination." : "Selected destination")
            Text((selection ?? current).formatted)
                .font(.system(size: 12, design: .monospaced))
                .textSelection(.enabled)
            if let point = selection {
                HStack {
                    Button(session.busy ? "Teleporting…" : "Teleport here") {
                        attemptedTeleport = true
                        session.teleport(to: point)
                    }
                        .foregroundColor(.white).buttonStyle(.borderedProminent)
                        .disabled(!session.canTeleport)
                    Button("Clear") { selection = nil }.buttonStyle(.bordered)
                }
                if attemptedTeleport {
                    Text(session.busy ? "Teleporting…" : session.message)
                        .font(.system(size: 11)).foregroundColor(Color(white: 0.35))
                }
            }
            Button(action: { recenterRequest = UUID() }) {
                Label("Center on simulated location", systemImage: "location.fill")
            }
            .foregroundColor(Color(red: 0.16, green: 0.40, blue: 0.82))
            .buttonStyle(.bordered)
        }
        .onChange(of: selection) { _ in attemptedTeleport = false }
    }
}

private struct OverlayOptionsPanel: View {
    @ObservedObject var session: OverlaySession
    @ObservedObject var preferences: OverlayPreferences
    private let blue = Color(red: 0.16, green: 0.40, blue: 0.82)
    private let ink = Color(white: 0.12)
    private let speeds = [5.0, 12, 25, 60]
    private let labels = ["Walk", "Run", "Bike", "Car"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                switch preferences.section {
                case "feed": FeedPreview()
                case "feed-filters": FeedPreview(showFilters: true)
                case "map": OverlayMapPanel(session: session)
                case "speed": speedSection
                case "appearance": appearanceSection
                default: teleportSection
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .font(.system(size: 13)).padding(14)
        }
        .id(preferences.section)
        .foregroundColor(ink)
        .tint(blue).background(Color.white)
        .environment(\.colorScheme, .light)
        .preferredColorScheme(.light)
    }
    private var teleportSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("Teleport")
            Text(session.target?.formatted ?? "latitude, longitude")
                .font(.system(size: 13, design: .monospaced)).lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading).padding(10)
                .background(Color(white: 0.95)).cornerRadius(8)
            HStack {
                Button("Paste", action: session.pasteCoordinates)
                    .foregroundColor(blue).buttonStyle(.bordered)
                Button(session.busy ? "Teleporting…" : "Teleport", action: session.teleport)
                    .foregroundColor(.white)
                    .buttonStyle(.borderedProminent).disabled(!session.readyToTeleport)
            }
            Text(session.message).font(.system(size: 11)).foregroundColor(Color(white: 0.35))
        }
    }

    private var speedSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("Speed")
            HStack(spacing: 5) {
                ForEach(0..<4, id: \.self) { index in
                    Button(labels[index]) {
                        preferences.options.speedKmh = speeds[index]
                        session.resetInput()
                    }
                    .font(.system(size: 12))
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                    .background(abs(preferences.options.speedKmh - speeds[index]) < 0.01 ? blue : Color(white: 0.94))
                    .foregroundColor(abs(preferences.options.speedKmh - speeds[index]) < 0.01 ? .white : ink)
                    .cornerRadius(7)
                }
            }
            Text(String(format: "%.1f km/h", preferences.options.speedKmh)).font(.system(size: 13, weight: .medium))
            Slider(value: $preferences.options.speedKmh, in: 1...120, step: 0.5)
        }
    }

    private var appearanceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading("Appearance")
            HStack {
                Text("Joystick size")
                Spacer()
                Text("\(Int(preferences.options.joystickSize)) pt").monospacedDigit()
            }
            Slider(value: $preferences.options.joystickSize, in: 90...220, step: 5)
            HStack {
                Text("Button opacity")
                Spacer()
                Text("\(Int((preferences.options.opacity * 100).rounded()))%").monospacedDigit()
            }
            Slider(value: $preferences.options.opacity, in: 0.2...1, step: 0.05)
            Toggle("Show joystick", isOn: Binding(
                get: { preferences.options.joystickVisible },
                set: { value in
                    session.pause()
                    preferences.options.joystickVisible = value
                    session.refresh()
                }))
            Button("Reset controls") {
                session.pause()
                preferences.options = FloatingOptions()
                session.refresh()
            }.foregroundColor(blue).buttonStyle(.bordered)
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.system(size: 15, weight: .semibold))
    }
}

@objc(AJOverlayFactory)
public final class OverlayFactory: NSObject {
    private static let session = OverlaySession()
    private static var preferences: OverlayPreferences { .shared }
    @objc public static func makeJoystickController() -> UIViewController {
        let controller = UIHostingController(rootView: OverlayStick(session: session, preferences: preferences))
        controller.view.backgroundColor = .clear
        return controller
    }
    @objc public static func makeOptionsController() -> UIViewController {
        let controller = UIHostingController(rootView: OverlayOptionsPanel(session: session, preferences: preferences))
        controller.overrideUserInterfaceStyle = .light
        controller.view.backgroundColor = .white
        return controller
    }
    @objc public static func showSection(_ section: String) {
        preferences.section = section
    }
    @objc public static func joystickSize() -> Double { preferences.options.joystickSize }
    @objc public static func overlayOpacity() -> Double { preferences.options.opacity }
    @objc public static func joystickVisible() -> Bool { preferences.options.joystickVisible }
    @objc public static func isPaused() -> Bool { preferences.paused }
    @objc public static func toggleJoystick() {
        session.pause()
        preferences.options.joystickVisible.toggle()
        session.refresh()
    }
    @objc public static func togglePause() {
        session.pause()
        preferences.paused.toggle()
        session.refresh()
    }
    @objc public static func pause() { session.pause() }
    @objc public static func resume() { session.refresh() }
    @objc public static func teleportToNextFeed() -> Bool {
        if session.busy { return true }
        let progress = FeedProgress.shared
        guard session.canTeleport else {
            progress.message = "Float is connecting. Try again in a moment."
            return false
        }
        guard let entry = FeedPreview.nextOverlayEntry(), let coordinate = CoordinateInput.parse(entry.coordinates) else {
            progress.message = nil
            return false
        }
        session.teleport(to: coordinate) { succeeded in
            if succeeded { progress.visited.insert(entry.id) }
            progress.message = succeeded ? "Teleported to \(entry.name)" : "Teleport failed. The item is still available."
            let feedback = UINotificationFeedbackGenerator()
            feedback.notificationOccurred(succeeded ? .success : .error)
        }
        return true
    }
}
