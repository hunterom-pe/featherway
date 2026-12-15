#!/bin/bash
# Compile the shipped Swift models against bundled data, without launching the app.
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
cd "$root/Featherway"
cp CourseScorecards.json "$scratch/"
{
    sed '/^enum RoundWeatherService/,$d' RoundWeather.swift
    sed '/^struct SightingDay:/,$d' SightingFiles.swift
    sed '/^struct StarterBird:/,$d' BirdDiscoveryView.swift
    cat "$root/Tests/OfflineChecks.swift"
} > "$scratch/main.swift"
cd "$scratch"
swiftc -module-cache-path "${TMPDIR:-/tmp}/featherway-test-modules" main.swift -o check
./check
