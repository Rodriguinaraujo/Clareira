#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -module-cache-path .build/module-cache Sources/Clareira/FirstRun.swift Tests/ClareiraTests/FirstRunTests.swift -o .build/first-run-tests
.build/first-run-tests

mkdir -p .build/language-tests
cp Sources/Clareira/English.strings .build/language-tests/
swiftc -module-cache-path .build/module-cache Sources/Clareira/Language.swift Tests/ClareiraTests/LanguageTests.swift -o .build/language-tests/check
.build/language-tests/check -ClareiraLanguage pt
.build/language-tests/check -ClareiraLanguage en

swiftc -module-cache-path .build/module-cache Sources/Clareira/GitHubRelease.swift Tests/ClareiraTests/GitHubReleaseTests.swift -o .build/release-tests
.build/release-tests

swiftc -module-cache-path .build/module-cache -D FAN_TRUST_TEST Sources/Clareira/Fan{IPC,Trust}.swift Scripts/FanBroker.swift Tests/ClareiraTests/FanTrustTests.swift -o .build/fan-trust-tests
codesign -f -s - -i local.clareira.fan-tests --options runtime .build/fan-trust-tests
client=$(codesign -dv --verbose=4 .build/fan-trust-tests 2>&1 | awk -F= '/^CDHash=/{print $2}')
.build/fan-trust-tests "$client"
