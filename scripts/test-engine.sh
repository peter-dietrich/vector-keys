#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
swiftc Sources/KeysEngine.swift Tests/EngineTests.swift -o "$TMP/engine-tests"
"$TMP/engine-tests"
