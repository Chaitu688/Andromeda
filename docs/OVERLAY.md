# Cross-app overlay development package

The 0.1.0 package below was confirmed working by the user. For the 0.2.0 separate
joystick and blue-menu update, see [BLUE-MENU.md](BLUE-MENU.md).

Target device: the user's iPhone 11 Pro Max, iOS 17.1.2, Dopamine 3.0.13.
The prior app-only build was installed and its existing joystick and Stop controls
were confirmed to work. This version adds an experimental cross-app companion.

## Packages and installation

The Codemagic workflow now builds two packages from the same source revision:

- `Andromeda-development.tipa`: Andromeda 2.5.2, development build 2, with a **Float** action.
- `Andromeda-overlay_0.1.0_iphoneos-arm64.deb`: rootless SpringBoard UI and location service.

Install the TIPA through TrollStore Lite. Install the DEB with the jailbreak package
manager and respring to load the overlay into SpringBoard. The package uses the
existing ElleKit installation and does not install a jailbreak or exploit.

After installation, pick a location in Andromeda, tap **Float**, and switch to Maps.
The same joystick interface is hosted by the companion. Drag the title to reposition,
pinch to resize, use **−/+** to collapse/expand, and use **×** to stop simulation.
Releasing the joystick, collapsing, repositioning, and locking pause movement at the
last location. Stop ends simulation; check Maps receives a fresh ordinary location.

Test the following before depending on it: cross-app visibility, touches outside the
panel, movement/release, speed changes, Stop, lock/unlock, orientation changes, app
termination, service restart and uninstall. Compilation alone cannot establish these.
Private SpringBoard interfaces and simulation entitlements still need device validation.

## Architecture

- **App:** retains its existing in-app joystick and adds Float. Without the service,
  ordinary simulation falls back to the already-tested app implementation.
- **SpringBoard UI:** loads only into `com.apple.springboard`. It reuses `JoystickView`,
  movement math and timer. Its transparent window rejects hits outside the panel and
  does not take key-window focus. It queries lock state and hides if the query is
  unavailable. It does not change locking or authentication behavior.
- **Service:** runs as mobile, owns the private `CLSimulationManager`, and accepts a
  small typed protocol on a user-only local Unix socket. It has no network listener.
  Each move explicitly sets a coordinate, so a disconnected controller does not drift.
- **Ownership:** activating Float creates a generation identifier. Old movement and
  close commands are rejected after ownership changes. App location updates end the
  floating session. Auto-stop uses a monotonic deadline in the service so it continues
  while the app is backgrounded.

The app and service have the simulation entitlement; the SpringBoard overlay only
provides UI and sends local commands. The package does not inject into foreground apps
or add anti-cheat evasion. Game compatibility is unverified.

## Build and recovery

The build uses Xcode's arm64e toolchain for the UI, arm64 for the service, `ldid` and
`dpkg-deb`. It does not require a Theos installation or a paid Apple developer account.
Codemagic produces matching source archives and checksum files with both packages.
GitHub Actions runs movement and protocol/state checks on Linux; the macOS Actions
job is now manual, since Codemagic is the selected app-build provider.

To remove the prototype, stop simulation, remove **Andromeda Overlay** from the package
manager, and respring. Removing the package stops the service. If the tweak causes
SpringBoard to enter safe mode, remove this companion there before respringing. Keep
the previously working app-only TIPA available as a rollback. Do not replace system
binaries or disable device authentication to make an overlay work.
