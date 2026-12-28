import Foundation

var count = 0
func check(_ value: @autoclosure () -> Bool, _ message: String) {
    count += 1
    if !value() { fatalError(message) }
}
let point = FloatingCoordinate(latitude: 12.3456, longitude: -78.9012)
check(CoordinateInput.parse("12.3456, -78.9012") == point, "Parse decimal pair")
check(CoordinateInput.parse("  (12.3456; −78.9012)  ") == point, "Parse parentheses, semicolon and unicode minus")
check(CoordinateInput.parse("12.3456 -78.9012") == point, "Parse whitespace pair")
check(CoordinateInput.parse("geo:12.3456,-78.9012?q=label") == point, "Parse geo URI")
check(CoordinateInput.parse("90, 180") == .init(latitude: 90, longitude: 180), "Allow boundary coordinates")
check(CoordinateInput.parse("91, 0") == nil, "Reject latitude outside range")
check(CoordinateInput.parse("0, -181") == nil, "Reject longitude outside range")
check(CoordinateInput.parse("1, 2, 3") == nil, "Reject extra values")
check(CoordinateInput.parse("nan, 0") == nil, "Reject NaN")
check(CoordinateInput.parse("1e999, 0") == nil, "Reject infinite numeric value")
check(CoordinateInput.parse("go to 1, 2") == nil, "Reject prose rather than guessing")
check(CoordinateInput.parse("") == nil, "Reject empty clipboard")
check(CoordinateInput.parse(String(repeating: "0", count: 300) + ", 0") == nil, "Bound input length")
check(CoordinateInput.parse(point.formatted) == point, "Formatted coordinates can be pasted back")

let suite = "AndromedaOverlayTests-" + UUID().uuidString
let defaults = UserDefaults(suiteName: suite)!
check(FloatingOptions.load(from: defaults) == FloatingOptions(), "Fresh install has usable defaults")
let customized = FloatingOptions(joystickSize: 205, opacity: 0.4, speedKmh: 12.5, joystickVisible: false)
customized.save(to: defaults)
check(FloatingOptions.load(from: defaults) == customized, "Size, opacity, speed and visibility survive reload")
defaults.set(0, forKey: "AJOpacity")
defaults.set(999, forKey: "AJStickSize")
let bounded = FloatingOptions.load(from: defaults)
check(bounded.opacity >= 0.2 && bounded.joystickSize <= 220, "Corrupt preferences cannot hide all controls or overflow screen")
let nonfinite = FloatingOptions(joystickSize: .nan, opacity: .infinity, speedKmh: -.infinity)
check(nonfinite == FloatingOptions(), "Nonfinite settings fall back to usable defaults")
defaults.removePersistentDomain(forName: suite)
print("Passed \(count) coordinate/settings checks")
