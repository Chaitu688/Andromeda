import Foundation
import CoreLocation
import Darwin

final class NativeSimulation {
    private let simulator = CLSimulationManager()
    private var simulated = false

    private func notify(_ name: String) {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(rawValue: name as CFString), nil, nil, true)
    }

    func stop() {
        if simulated {
            simulator.stopLocationSimulation()
            simulator.clearSimulatedLocations()
            simulator.flush()
        }
        simulated = false
        notify("AutomaticTimeZoneUpdateNeeded")
    }

    func apply(_ position: OverlayPosition) {
        let value = CLLocation(
            coordinate: .init(latitude: position.latitude, longitude: position.longitude),
            altitude: position.altitude, horizontalAccuracy: 5, verticalAccuracy: 5,
            timestamp: Date())
        simulator.stopLocationSimulation()
        simulator.clearSimulatedLocations()
        simulator.appendSimulatedLocation(value)
        simulator.flush()
        simulator.startLocationSimulation()
        simulated = true
        notify("AutomaticTimeZoneUpdateNeeded")
    }
}

let manager = FileManager.default
try manager.createDirectory(atPath: OverlayClient.directory, withIntermediateDirectories: true,
                            attributes: [.posixPermissions: 0o700])
if manager.fileExists(atPath: OverlayClient.socketPath) {
    let attributes = try manager.attributesOfItem(atPath: OverlayClient.socketPath)
    guard attributes[.type] as? FileAttributeType == .typeSocket,
          (attributes[.ownerAccountID] as? NSNumber)?.uint32Value == getuid() else {
        fatalError("Unexpected object at overlay socket path")
    }
    try manager.removeItem(atPath: OverlayClient.socketPath)
}
let listener = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
guard listener >= 0 else { fatalError("Cannot create overlay listener") }
var addr = OverlayClient.address()
let bound = withUnsafePointer(to: &addr) { pointer in
    pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        Darwin.bind(listener, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
    }
}
guard bound == 0, chmod(OverlayClient.socketPath, 0o600) == 0,
      Darwin.listen(listener, 8) == 0,
      fcntl(listener, F_SETFL, O_NONBLOCK) == 0 else {
    fatalError("Cannot bind overlay listener")
}
let native = NativeSimulation()
let service = OverlayState(apply: native.apply, stop: native.stop, visibility: { visible in
    let name = visible ? OverlayNotifications.show : OverlayNotifications.hide
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        CFNotificationName(rawValue: name as CFString), nil, nil, true)
})
let source = DispatchSource.makeReadSource(fileDescriptor: listener, queue: .main)
source.setEventHandler {
    while true {
        let client = Darwin.accept(listener, nil, nil)
        if client < 0 { break }
        OverlayClient.configure(client)
        var uid: uid_t = 0
        var gid: gid_t = 0
        let permitted = getpeereid(client, &uid, &gid) == 0 && (uid == getuid() || uid == 0)
        if permitted, let packet = OverlayClient.readPacket(client),
           let command = try? JSONDecoder().decode(OverlayCommand.self, from: packet),
           let response = try? JSONEncoder().encode(service.handle(command)) {
            OverlayClient.writePacket(response, to: client)
        }
        Darwin.close(client)
    }
}
source.resume()
let autoStop = DispatchSource.makeTimerSource(queue: .main)
autoStop.schedule(deadline: .now() + 1, repeating: 1)
autoStop.setEventHandler { service.expireIfNeeded() }
autoStop.resume()
Darwin.signal(SIGTERM, SIG_IGN)
let termination = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
termination.setEventHandler {
    service.stop()
    Darwin.close(listener)
    unlink(OverlayClient.socketPath)
    exit(0)
}
termination.resume()
dispatchMain()
