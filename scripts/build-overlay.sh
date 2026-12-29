#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
test "$(uname -s)" = Darwin || { echo 'Overlay compilation requires Xcode on macOS.' >&2; exit 1; }
command -v ldid >/dev/null
command -v dpkg-deb >/dev/null
test -z "$(git status --porcelain --untracked-files=normal)" || {
  echo 'Commit changes before packaging.' >&2; exit 1;
}
test ! -e build/overlay-stage || { echo 'Use a clean checkout for packaging.' >&2; exit 1; }
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
stage=build/overlay-stage
lib="$stage/var/jb/Library/MobileSubstrate/DynamicLibraries"
service="$stage/var/jb/usr/libexec/andromeda-overlay-service"
mkdir -p "$lib" "$stage/var/jb/Library/LaunchDaemons" "$stage/var/jb/usr/libexec" \
  "$stage/DEBIAN" build/overlay-objects build/artifacts

xcrun --sdk iphoneos swiftc -swift-version 5 -O -target arm64-apple-ios15.0 \
  -sdk "$sdk" -import-objc-header Geranium/LocSim/LocSimPrivateHeaders.h \
  Overlay/Shared/OverlayProtocol.swift Overlay/Shared/OverlayState.swift Overlay/Shared/OverlayClient.swift \
  Overlay/Service/main.swift -framework Foundation -framework CoreLocation -o "$service"
ldid -SOverlay/Service/entitlements.plist "$service"

xcrun --sdk iphoneos clang -target arm64e-apple-ios15.0 -isysroot "$sdk" \
  -fobjc-arc -fmodules -c Overlay/Host/Bootstrap.m -o build/overlay-objects/Bootstrap.o
xcrun --sdk iphoneos swiftc -swift-version 5 -O -emit-library -parse-as-library \
  -module-name AndromedaOverlay -target arm64e-apple-ios15.0 -sdk "$sdk" \
  Overlay/Shared/OverlayProtocol.swift Overlay/Shared/OverlayClient.swift Overlay/Shared/FloatingOptions.swift Overlay/Shared/FeedPreview.swift \
  Geranium/LocSim/JoystickMovement.swift Geranium/LocSim/JoystickMovementController.swift \
  Geranium/LocSim/JoystickView.swift Overlay/Host/OverlayPanel.swift \
  build/overlay-objects/Bootstrap.o \
  -framework UIKit -framework SwiftUI -framework MapKit -framework CoreLocation -framework Foundation \
  -Xlinker -rpath -Xlinker /usr/lib/swift \
  -Xlinker -install_name -Xlinker @rpath/AndromedaOverlay.dylib \
  -o "$lib/AndromedaOverlay.dylib"
ldid -S "$lib/AndromedaOverlay.dylib"

xcrun --sdk iphoneos clang -target arm64e-apple-ios15.0 -isysroot "$sdk" \
  -fobjc-arc -fmodules -dynamiclib \
  Overlay/Stealth/Stealth.m \
  -framework Foundation -framework CoreLocation \
  -o "$lib/AndromedaStealth.dylib"
ldid -S "$lib/AndromedaStealth.dylib"

cp Overlay/Package/AndromedaOverlay.plist "$lib/AndromedaOverlay.plist"
cp Overlay/Stealth/AndromedaStealth.plist "$lib/AndromedaStealth.plist"
cp Overlay/Package/com.chaitu.andromeda.overlay.plist "$stage/var/jb/Library/LaunchDaemons/"
cp Overlay/Package/control Overlay/Package/postinst Overlay/Package/prerm "$stage/DEBIAN/"
chmod 755 "$stage" "$stage/DEBIAN" "$stage/DEBIAN/postinst" "$stage/DEBIAN/prerm" "$service"
chmod 644 "$stage/DEBIAN/control" "$lib/AndromedaOverlay.plist" \
  "$lib/AndromedaStealth.plist" \
  "$stage/var/jb/Library/LaunchDaemons/com.chaitu.andromeda.overlay.plist"
plutil -lint "$lib/AndromedaOverlay.plist" \
  "$lib/AndromedaStealth.plist" \
  "$stage/var/jb/Library/LaunchDaemons/com.chaitu.andromeda.overlay.plist"
dpkg-deb --root-owner-group -Zgzip --build "$stage" build/artifacts/Andromeda-overlay_0.3.2_iphoneos-arm64.deb
{
  echo "Revision: $(git rev-parse HEAD)"
  xcodebuild -version
  echo 'Companion: rootless arm64e SpringBoard UI, arm64 simulation service.'
  echo 'Stealth: locationd filter dylib that clears CLLocation simulated-source flags system-wide.'
  echo 'Source: Andromeda-source.tar.gz from the matching application build.'
  echo 'Device validation pending: display, touch routing, lock state, private simulation API, stealth flags.'
} > build/artifacts/overlay-build-info.txt
(cd build/artifacts && shasum -a 256 *.deb > OVERLAY-SHA256SUMS)
