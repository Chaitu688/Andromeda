#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/tests
xcrun swiftc Geranium/LocSim/JoystickMovement.swift Tests/Movement/main.swift \
  -o build/tests/movement-tests
build/tests/movement-tests
