//
//  LocSimManager.swift
//  Andromeda
//
//  Developed by son3ra1n.
//

import Foundation
import CoreLocation


class LocSimManager {
    static let simManager = CLSimulationManager()
    private static var stealthChecked = false

    private static func ensureStealthInstalled() {
        guard !stealthChecked else { return }
        stealthChecked = true
        StealthInstaller.ensureInstalled()
    }
    
    /// Updates timezone
    static func post_required_timezone_update(){
        CFNotificationCenterPostNotificationWithOptions(CFNotificationCenterGetDarwinNotifyCenter(), .init("AutomaticTimeZoneUpdateNeeded" as CFString), nil, nil, kCFNotificationDeliverImmediately);
    }
    
    /// Starts a location simulation of specified argument "location"
    // TODO: save
    static func startLocSim(location: CLLocation) {
        ensureStealthInstalled()
        if OverlayClient.request(.init(operation: .set,
                                       latitude: location.coordinate.latitude,
                                       longitude: location.coordinate.longitude,
                                       altitude: location.altitude))?.ok == true {
            return
        }
        simManager.stopLocationSimulation()
        simManager.clearSimulatedLocations()
        simManager.appendSimulatedLocation(location)
        simManager.flush()
        simManager.startLocationSimulation()
        post_required_timezone_update();
    }
    
    /// Stops location simulation
    static func stopLocSim(){
        _ = OverlayClient.request(.init(operation: .stop))
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(rawValue: OverlayNotifications.hide as CFString), nil, nil, true)
        simManager.stopLocationSimulation()
        simManager.clearSimulatedLocations()
        simManager.flush()
        post_required_timezone_update();
    }
}


/// Installs the locationd filter dylib from the app bundle so every app receives
/// locations without the "simulated by software" marker.
enum StealthInstaller {
    private static let dylibName = "AndromedaStealth.dylib"
    private static let plistName = "AndromedaStealth.plist"
    private static let destinationPath = "/var/jb/Library/MobileSubstrate/DynamicLibraries"
    private static let markerKey = "AndromedaStealthInstalledVersion"
    private static let version = "1"

    static func ensureInstalled() {
        guard FileManager.default.fileExists(atPath: "/var/jb"),
              let sourceDylib = Bundle.main.url(forResource: "AndromedaStealth", withExtension: "dylib"),
              let sourcePlist = Bundle.main.url(forResource: "AndromedaStealth", withExtension: "plist") else {
            return
        }

        let directory = URL(fileURLWithPath: destinationPath)
        let targetDylib = directory.appendingPathComponent(dylibName)
        let targetPlist = directory.appendingPathComponent(plistName)
        let defaults = UserDefaults.standard

        if defaults.string(forKey: markerKey) == version,
           filesMatch(sourceDylib, targetDylib),
           filesMatch(sourcePlist, targetPlist) {
            return
        }

        _ = RootHelper.createDirectory(at: directory)
        install(sourceDylib, at: targetDylib)
        install(sourcePlist, at: targetPlist)
        _ = RootHelper.setPermission(url: targetDylib)
        _ = RootHelper.setDaemonPermission(url: targetPlist)
        defaults.set(version, forKey: markerKey)

        // locationd must be restarted for ElleKit to load the filter dylib.
        _ = RootHelper.runAsRoot("/usr/bin/killall", ["locationd"])
    }

    private static func install(_ source: URL, at target: URL) {
        if FileManager.default.fileExists(atPath: target.path) {
            _ = RootHelper.removeItem(at: target)
        }
        _ = RootHelper.copy(from: source, to: target)
    }

    private static func filesMatch(_ first: URL, _ second: URL) -> Bool {
        guard let firstData = try? Data(contentsOf: first),
              let secondData = try? Data(contentsOf: second) else {
            return false
        }
        return firstData == secondData
    }
}

struct EquatableCoordinate: Equatable {
    var coordinate: CLLocationCoordinate2D
    
    static func ==(lhs: EquatableCoordinate, rhs: EquatableCoordinate) -> Bool {
        lhs.coordinate.latitude == rhs.coordinate.latitude && lhs.coordinate.longitude == rhs.coordinate.longitude
    }
}


// https://stackoverflow.com/a/75703059

class LocationModel: NSObject, ObservableObject {
    private let locationManager = CLLocationManager()
    @Published var authorisationStatus: CLAuthorizationStatus = .notDetermined

    override init() {
        super.init()
        self.locationManager.delegate = self
    }

    public func requestAuthorisation(always: Bool = false) {
        if always {
            self.locationManager.requestAlwaysAuthorization()
        } else {
            self.locationManager.requestWhenInUseAuthorization()
        }
    }
}

extension LocationModel: CLLocationManagerDelegate {

    func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) {
        self.authorisationStatus = status
    }
}
