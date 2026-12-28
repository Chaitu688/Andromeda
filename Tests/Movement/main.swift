import Foundation

typealias Point = JoystickMovement.Coordinate
var assertions = 0
func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    assertions += 1
    if !condition() { fatalError(message) }
}
func advance(_ point: Point, _ x: Double, _ y: Double,
             speed: Double = 1.4, elapsed: Double = 0.3) -> Point {
    JoystickMovement.advance(point, x: x, y: y, speed: speed, elapsed: elapsed)
}
func distance(_ a: Point, _ b: Point) -> Double {
    let radians = Double.pi / 180
    let dLat = (b.latitude - a.latitude) * radians
    let dLon = (b.longitude - a.longitude) * radians
    let h = pow(sin(dLat / 2), 2)
        + cos(a.latitude * radians) * cos(b.latitude * radians) * pow(sin(dLon / 2), 2)
    return 6_371_000 * 2 * asin(min(1, sqrt(h)))
}

let origin = Point(latitude: 0, longitude: 0)
let east = advance(origin, 1, 0)
let north = advance(origin, 0, -1)
check(east.longitude > 0 && abs(east.latitude) < 1e-10, "Right must move east")
check(north.latitude > 0 && abs(north.longitude) < 1e-10, "Up must move north")
check(advance(origin, 0, 1).latitude < 0, "Down must move south")
check(advance(origin, -1, 0).longitude < 0, "Left must move west")
check(abs(distance(origin, east) - 0.42) < 1e-6, "Speed must be measured in meters per second")
check(abs(distance(origin, advance(origin, 1, -1)) - 0.42) < 1e-6,
      "Diagonal input must not increase speed")
check(abs(distance(origin, advance(origin, 0.5, 0)) - 0.21) < 1e-6,
      "Partial input must scale speed")
check(advance(origin, 0, 0) == origin, "Neutral input must stay still")
check(advance(origin, .nan, 0) == origin, "Invalid input must stay still")
check(advance(origin, 1, 0, speed: -1) == origin, "Negative speed must stay still")
check(advance(origin, 1, 0, elapsed: -1) == origin, "Negative time must stay still")
check(advance(origin, 1, 0, elapsed: .infinity) == origin, "Infinite time must stay still")
check(abs(distance(origin, advance(origin, 1, 0, elapsed: 60)) - 0.7) < 1e-6,
      "A suspended interval must not cause a large jump")
let wrapped = advance(Point(latitude: 0, longitude: 179.999999), 1, 0)
check(wrapped.longitude < 0 && wrapped.longitude >= -180, "Longitude must wrap at the dateline")
let pole = advance(Point(latitude: 90, longitude: 0), 1, 0)
check(pole.latitude.isFinite && pole.longitude.isFinite && abs(pole.latitude) <= 90,
      "Movement at a pole must remain valid")
let invalid = Point(latitude: 91, longitude: 0)
check(advance(invalid, 1, 0) == invalid, "Invalid starting coordinate must be rejected")
print("Passed \(assertions) movement checks")
