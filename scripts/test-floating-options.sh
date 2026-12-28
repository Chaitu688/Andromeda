#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/tests
if [ "$(uname -s)" = Darwin ]; then compiler=(xcrun swiftc); else compiler=(swiftc); fi
"${compiler[@]}" -swift-version 5 Overlay/Shared/FloatingOptions.swift Tests/FloatingOptions/main.swift \
  -o build/tests/floating-options-tests
build/tests/floating-options-tests
