import Foundation

enum OverlayOperation: String, Codable {
    case status, activate, set, move, pause, show, hide, stop, timer
}

struct OverlayCommand: Codable {
    var operation: OverlayOperation
    var generation: String? = nil
    var latitude: Double? = nil
    var longitude: Double? = nil
    var altitude: Double? = nil
    var duration: Double? = nil

    var validLocation: Bool {
        guard let latitude = latitude, let longitude = longitude,
              let altitude = altitude else { return false }
        return latitude.isFinite && longitude.isFinite && altitude.isFinite
            && (-90...90).contains(latitude) && (-180...180).contains(longitude)
    }
}

struct OverlayReply: Codable {
    var ok: Bool
    var message: String? = nil
    var overlayEnabled: Bool = false
    var generation: String? = nil
    var latitude: Double? = nil
    var longitude: Double? = nil
    var altitude: Double? = nil
    var timerRemaining: Double = 0
}

enum OverlayNotifications {
    static let show = "com.chaitu.andromeda.overlay.show"
    static let hide = "com.chaitu.andromeda.overlay.hide"
}
