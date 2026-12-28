#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/tests
if [ "$(uname -s)" = Darwin ]; then compiler=(xcrun swiftc); else compiler=(swiftc); fi
"${compiler[@]}" -swift-version 5 Overlay/Shared/OverlayProtocol.swift Overlay/Shared/OverlayState.swift \
  Tests/OverlayProtocol/main.swift \
  -o build/tests/overlay-protocol-tests
build/tests/overlay-protocol-tests
