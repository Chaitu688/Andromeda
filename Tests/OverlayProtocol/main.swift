import Foundation

var checks = 0
func check(_ value: @autoclosure () -> Bool, _ message: String) {
    checks += 1
    if !value() { fatalError(message) }
}
let valid = OverlayCommand(operation: .activate, latitude: 51, longitude: -1, altitude: 0)
check(valid.validLocation, "Valid activation location")
check(!OverlayCommand(operation: .move, latitude: 91, longitude: 0, altitude: 0).validLocation,
      "Reject invalid latitude")
check(!OverlayCommand(operation: .move, latitude: 0, longitude: 181, altitude: 0).validLocation,
      "Reject invalid longitude")
check(!OverlayCommand(operation: .move, latitude: 0, longitude: 0, altitude: .infinity).validLocation,
      "Reject nonfinite altitude")
check(!OverlayCommand(operation: .move).validLocation, "Reject missing coordinates")
let encoded = try JSONEncoder().encode(valid)
let decoded = try JSONDecoder().decode(OverlayCommand.self, from: encoded)
check(decoded.operation == .activate && decoded.validLocation, "Command round trip")
let unknown = Data("{\"operation\":\"execute\"}".utf8)
check((try? JSONDecoder().decode(OverlayCommand.self, from: unknown)) == nil, "Reject unknown operation")
let wrongType = Data("{\"operation\":\"move\",\"latitude\":true,\"longitude\":0,\"altitude\":0}".utf8)
check((try? JSONDecoder().decode(OverlayCommand.self, from: wrongType)) == nil, "Reject boolean coordinates")
let reply = OverlayReply(ok: true, overlayEnabled: true, generation: "session", latitude: 51, longitude: -1, altitude: 0)
let response = try JSONDecoder().decode(OverlayReply.self, from: JSONEncoder().encode(reply))
check(response.overlayEnabled && response.generation == "session", "Reply carries session state")
var updates: [OverlayPosition] = []
var stops = 0
var visibility: [Bool] = []
let state = OverlayState(apply: { updates.append($0) }, stop: { stops += 1 },
                         visibility: { visibility.append($0) })
let first = state.handle(valid)
check(first.ok && first.overlayEnabled && first.generation != nil, "Activation opens a session")
check(updates.count == 1 && visibility.last == true, "Activation applies the chosen location")
let stale = OverlayCommand(operation: .move, generation: "old", latitude: 52, longitude: 0, altitude: 0)
check(!state.handle(stale).ok && updates.count == 1, "Stale movement cannot change location")
let move = OverlayCommand(operation: .move, generation: first.generation,
                          latitude: 52, longitude: 0, altitude: 0)
check(state.handle(move).ok && updates.count == 2, "Current session can move")
check(state.handle(.init(operation: .pause, generation: first.generation)).ok
      && updates.count == 2, "Pause holds the last location")
let second = state.handle(valid)
check(second.generation != first.generation, "Reactivation changes session generation")
check(!state.handle(move).ok, "Old generation cannot move a new session")
check(!state.handle(.init(operation: .stop, generation: first.generation)).ok && stops == 0,
      "Delayed close cannot stop a newer session")
let manual = state.handle(.init(operation: .set, latitude: 10, longitude: 20, altitude: 0))
check(manual.ok && !manual.overlayEnabled && visibility.last == false,
      "App location update takes ownership and hides floating controls")
check(!state.handle(.init(operation: .move, generation: second.generation,
                          latitude: 53, longitude: 0, altitude: 0)).ok,
      "Floating movement cannot override app mode")
check(state.handle(.init(operation: .stop)).ok && stops == 1, "Global Stop stops simulation")
let final = state.handle(.init(operation: .status))
check(final.ok && !final.overlayEnabled && final.latitude == nil, "Stop clears session and coordinates")
var clock: TimeInterval = 100
var timerStops = 0
let timed = OverlayState(apply: { _ in }, stop: { timerStops += 1 }, visibility: { _ in }, now: { clock })
var timedCommand = valid
timedCommand.duration = 15
check(timed.handle(timedCommand).timerRemaining == 15, "Activation carries auto-stop timer")
clock = 110
check(timed.handle(.init(operation: .status)).timerRemaining == 5, "Timer uses elapsed time")
clock = 116
timed.expireIfNeeded()
check(timerStops == 1 && !timed.handle(.init(operation: .status)).overlayEnabled,
      "Service expiry stops simulation without app foreground activity")
timed.expireIfNeeded()
check(timerStops == 1, "Expiry stops once")
check(!timed.handle(.init(operation: .timer, duration: -1)).ok, "Reject negative timer")
check(timed.handle(.init(operation: .timer, duration: 10)).ok, "Timer can be changed")
check(timed.handle(.init(operation: .timer, duration: 0)).timerRemaining == 0, "Timer can be cancelled")
clock = 200
timed.expireIfNeeded()
check(timerStops == 1, "Cancelled timer cannot stop a later session")
var hideUpdates: [OverlayPosition] = []
var hideStops = 0
var hideVisibility: [Bool] = []
let detachable = OverlayState(apply: { hideUpdates.append($0) }, stop: { hideStops += 1 },
                              visibility: { hideVisibility.append($0) }, now: { 200 })
var activeCommand = valid
activeCommand.duration = 45
let active = detachable.handle(activeCommand)
let lastMove = OverlayCommand(operation: .move, generation: active.generation,
                              latitude: 53, longitude: -2, altitude: 12)
check(detachable.handle(lastMove).ok, "Move before hiding the overlay")
check(!detachable.handle(.init(operation: .hide, generation: "stale")).ok,
      "A stale session cannot hide the active overlay")
let hidden = detachable.handle(.init(operation: .hide, generation: active.generation))
check(hidden.ok && !hidden.overlayEnabled && hidden.generation == nil && hideVisibility.last == false,
      "Hide closes the controls and invalidates their session")
check(hidden.latitude == 53 && hidden.longitude == -2 && hidden.altitude == 12
      && hidden.timerRemaining == 45 && hideStops == 0 && hideUpdates.count == 2,
      "Hide holds coordinates and timer without stopping or reapplying simulation")
check(!detachable.handle(lastMove).ok, "Old movement cannot change a hidden location")
let resumed = detachable.handle(.init(operation: .show))
check(resumed.ok && resumed.overlayEnabled && resumed.generation != active.generation
      && resumed.latitude == 53 && hideVisibility.last == true && hideUpdates.count == 2,
      "Reopen uses the held location without reapplying it")
check(detachable.handle(.init(operation: .stop)).ok && hideStops == 1,
      "Explicit Stop still restores real location")
check(!detachable.handle(.init(operation: .show)).ok, "A stopped session cannot be reopened")

print("Passed \(checks) overlay protocol/state checks")
