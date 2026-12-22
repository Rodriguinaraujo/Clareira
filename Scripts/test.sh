#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -module-cache-path .build/module-cache Sources/Clareira/FirstRun.swift Tests/ClareiraTests/FirstRunTests.swift -o .build/first-run-tests
.build/first-run-tests
