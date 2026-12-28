import Foundation

struct FloatingCoordinate: Equatable {
    let latitude: Double
    let longitude: Double
    var formatted: String {
        String(format: "%.6f, %.6f", locale: Locale(identifier: "en_US_POSIX"), latitude, longitude)
    }
}

enum CoordinateInput {
    /// Decimal pairs only. No geocoding or network request is made.
    static func parse(_ input: String) -> FloatingCoordinate? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "−", with: "-")
        if text.lowercased().hasPrefix("geo:") {
            text = String(text.dropFirst(4)).components(separatedBy: "?")[0]
        }
        if text.hasPrefix("("), text.hasSuffix(")") { text = String(text.dropFirst().dropLast()) }
        let number = #"([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?)"#
        let pattern = "^\\s*" + number + "(?:\\s*[,;]\\s*|\\s+)" + number + "\\s*$"
        guard text.utf8.count <= 256,
              let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let latRange = Range(match.range(at: 1), in: text),
              let lonRange = Range(match.range(at: 2), in: text),
              let lat = Double(text[latRange]), let lon = Double(text[lonRange]),
              lat.isFinite, lon.isFinite, (-90...90).contains(lat), (-180...180).contains(lon)
        else { return nil }
        return .init(latitude: lat, longitude: lon)
    }
}

struct FloatingOptions: Equatable {
    var joystickSize: Double
    var opacity: Double
    var speedKmh: Double
    var joystickVisible: Bool

    init(joystickSize: Double = 140, opacity: Double = 0.85,
         speedKmh: Double = 5, joystickVisible: Bool = true) {
        self.joystickSize = joystickSize.isFinite ? min(220, max(90, joystickSize)) : 140
        self.opacity = opacity.isFinite ? min(1, max(0.2, opacity)) : 0.85
        self.speedKmh = speedKmh.isFinite ? min(120, max(1, speedKmh)) : 5
        self.joystickVisible = joystickVisible
    }
    static func load(from defaults: UserDefaults) -> FloatingOptions {
        FloatingOptions(joystickSize: (defaults.object(forKey: "AJStickSize") as? NSNumber)?.doubleValue ?? 140,
                        opacity: (defaults.object(forKey: "AJOpacity") as? NSNumber)?.doubleValue ?? 0.85,
                        speedKmh: (defaults.object(forKey: "AJSpeed") as? NSNumber)?.doubleValue ?? 5,
                        joystickVisible: (defaults.object(forKey: "AJStickVisible") as? NSNumber)?.boolValue ?? true)
    }
    func save(to defaults: UserDefaults) {
        defaults.set(joystickSize, forKey: "AJStickSize")
        defaults.set(opacity, forKey: "AJOpacity")
        defaults.set(speedKmh, forKey: "AJSpeed")
        defaults.set(joystickVisible, forKey: "AJStickVisible")
    }
}
