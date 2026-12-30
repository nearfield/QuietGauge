#!/bin/sh
set -eu
cd "$(dirname "$0")"
mkdir -p build
swiftc -module-cache-path build/ModuleCache Sources/Readings.swift Tests/main.swift -o build/tests
build/tests
