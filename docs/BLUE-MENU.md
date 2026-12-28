# Separate joystick and blue menu — companion 0.2.0

This replaces the combined floating panel with the layout approved in the design preview.
The 0.1.0 companion was confirmed working on the user's Dopamine 3.0.13 device.
The location service and its command protocol are unchanged in this update.

## Controls

- Tap the solid blue location circle to expand or collapse the quick menu.
- Drag that circle to move the menu independently of the joystick.
- Drag the small handle above the gray joystick to reposition the joystick.
- Teleport opens the coordinates section. Copy a decimal `latitude, longitude` pair,
  tap Paste, inspect the preview, then tap Teleport. Clipboard access happens only
  when Paste is tapped; coordinates are not geocoded or sent to another service.
- Speed opens Walk/Run/Bike/Car presets and a 1–120 km/h slider.
- Appearance opens joystick size (90–220 points), button opacity (20–100%), joystick
  visibility and Reset controls. Size, opacity, speed and visibility are saved.
- Pause/Resume controls joystick input while holding the current simulated location.
- Stop ends simulation. The blue circle's X only collapses the menu.

The options card stays opaque so its sliders remain readable even at minimum button
opacity. The blue button, quick-menu buttons and joystick use the chosen opacity.
Opening options or repositioning the controls resets any held joystick input.
The previously implemented lock hiding, local socket, session ownership and service
auto-stop timer remain in place.

## Build and update

Run the existing Codemagic workflow on branch `ci/codemagic`, after refreshing the branch
to the new commit. Download its artifact ZIP and inspect the build result before updating.
The companion package is `Andromeda-overlay_0.2.0_iphoneos-arm64.deb`.

Upgrade this DEB through the same package manager used for 0.1.0 and respring. The already
installed Andromeda app remains protocol-compatible; its Float button can activate this
companion. The workflow also produces an optional updated TIPA with the same app features
and corrected development build metadata (build 3).

Device checks: menu expand/collapse, both drag handles, touch-through outside controls,
coordinate paste validation and teleport, speed presets, live size/opacity, saved settings
after respring, Show/Hide, Pause/Resume, Stop, lock/unlock and orientation changes.
The coordinate parser, settings persistence and existing movement/protocol state are
checked on Linux. Native iOS compilation and the redesigned UI still require Codemagic
and device verification.
