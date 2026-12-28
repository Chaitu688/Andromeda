import Foundation

/// UI-independent movement calculations shared by joystick hosts.
enum JoystickMovement {
    struct Coordinate: Equatable {
        var latitude: Double
        var longitude: Double
    }

    static func advance(_ coordinate: Coordinate, x: Double, y: Double,
                        speed: Double, elapsed: TimeInterval) -> Coordinate {
        guard coordinate.latitude.isFinite, coordinate.longitude.isFinite,
              (-90.0...90.0).contains(coordinate.latitude),
              (-180.0...180.0).contains(coordinate.longitude),
              x.isFinite, y.isFinite, speed.isFinite, elapsed.isFinite,
              speed > 0, elapsed > 0 else { return coordinate }

        let magnitude = hypot(x, y)
        guard magnitude.isFinite, magnitude > 0 else { return coordinate }
        // Screen coordinates: positive x = east, positive y = south.
        let bearing = atan2(x, -y)
        let distance = speed * min(magnitude, 1) * min(elapsed, 0.5)
        guard distance.isFinite else { return coordinate }
        let angularDistance = distance / 6_371_000
        let latitude = coordinate.latitude * .pi / 180
        let longitude = coordinate.longitude * .pi / 180
        let sineLatitude = sin(latitude) * cos(angularDistance)
            + cos(latitude) * sin(angularDistance) * cos(bearing)
        let newLatitude = asin(min(1, max(-1, sineLatitude)))
        let newLongitude = longitude + atan2(
            sin(bearing) * sin(angularDistance) * cos(latitude),
            cos(angularDistance) - sin(latitude) * sin(newLatitude)
        )
        let degrees = newLongitude * 180 / .pi
        let wrappedLongitude = (degrees + 540).truncatingRemainder(dividingBy: 360) - 180
        return Coordinate(latitude: newLatitude * 180 / .pi, longitude: wrappedLongitude)
    }
}
