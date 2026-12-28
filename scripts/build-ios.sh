#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
test "$(uname -s)" = Darwin || { echo 'This script requires macOS and Xcode.' >&2; exit 1; }
command -v ldid >/dev/null || { echo 'Install ldid with Homebrew first.' >&2; exit 1; }
test -z "$(git status --porcelain --untracked-files=normal)" || {
  echo 'Commit source changes before packaging so source archives match the binary.' >&2
  exit 1
}
mkdir -p build/artifacts
test ! -e build/Andromeda.xcresult || {
  echo 'Use a clean checkout or move build/Andromeda.xcresult before rebuilding.' >&2
  exit 1
}

# Keep the upstream helper and its existing entitlements unchanged for this milestone.
# Its corresponding source is pinned by the RootHelper submodule and included below.
test -s Geranium/GeraniumRootHelper
xcodebuild -resolvePackageDependencies -project Geranium.xcodeproj -scheme Geranium \
  -onlyUsePackageVersionsFromResolvedFile
xcodebuild -project Geranium.xcodeproj -scheme Geranium -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath build/DerivedData \
  -resultBundlePath build/Andromeda.xcresult \
  -disableAutomaticPackageResolution \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= \
  DEVELOPMENT_TEAM= ENABLE_DEBUG_DYLIB=NO \
  build 2>&1 | tee build/xcodebuild.log

app=build/staging/Payload/Geranium.app
test ! -e build/staging || { echo 'Move build/staging before rebuilding.' >&2; exit 1; }
mkdir -p build/staging/Payload
ditto build/DerivedData/Build/Products/Release-iphoneos/Geranium.app "$app"
chmod 755 "$app/Geranium" "$app/GeraniumRootHelper"

# Bundle the system-wide simulated-location hider; the app installs it into
# ElleKit's DynamicLibraries directory and restarts locationd on first use.
sdk=$(xcrun --sdk iphoneos --show-sdk-path)
xcrun --sdk iphoneos clang -target arm64e-apple-ios15.0 -isysroot "$sdk" \
  -fobjc-arc -fmodules -dynamiclib \
  Overlay/Stealth/Stealth.m \
  -framework Foundation -framework CoreLocation \
  -o "$app/AndromedaStealth.dylib"
cp Overlay/Stealth/AndromedaStealth.plist "$app/AndromedaStealth.plist"

# Sign nested code before the enclosing executable. Preserve the bundled helper signature.
while IFS= read -r -d '' library; do
  ldid -S "$library"
done < <(find "$app" -type f -name '*.dylib' -print0)
while IFS= read -r -d '' framework; do
  executable=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$framework/Info.plist")
  ldid -S "$framework/$executable"
done < <(find "$app" -type d -name '*.framework' -print0)
extension="$app/PlugIns/Bookmark Location in Geranium.appex"
ldid -S'Bookmark Location in Geranium/entitlements.plist' \
  "$extension/Bookmark Location in Geranium"
ldid -Sentitlements.plist "$app/Geranium"
ldid -e "$app/Geranium" > build/app-entitlements.plist
plutil -lint build/app-entitlements.plist

(cd build/staging && zip -qry ../artifacts/Andromeda-development.tipa Payload)
git archive --format=tar.gz --prefix=Andromeda/ HEAD > build/artifacts/Andromeda-source.tar.gz
test -f RootHelper/README.md || { echo 'Initialize the RootHelper submodule.' >&2; exit 1; }
git -C RootHelper archive --format=tar.gz --prefix=RootHelper/ HEAD \
  > build/artifacts/RootHelper-source.tar.gz
{
  echo "Revision: $(git rev-parse HEAD)"
  echo "RootHelper revision: $(git -C RootHelper rev-parse HEAD)"
  xcodebuild -version
  echo 'Milestone: Andromeda app with Float control and companion-service integration.'
  echo 'Cross-app display requires the separately built rootless Andromeda Overlay DEB.'
  echo 'Device verification is required before treating the overlay as functional.'
  echo 'RootHelper binary: unchanged from upstream; not rebuilt by this workflow.'
  echo 'Stealth: bundled locationd filter dylib; app installs it into /var/jb and restarts locationd.'
  echo 'Installation replaces the app with the same bundle identifier; export bookmarks first.'
} > build/artifacts/build-info.txt
(cd build/artifacts && shasum -a 256 *.tipa *.tar.gz build-info.txt > SHA256SUMS)
