#!/bin/bash
# Example: bash Tests/privacy.sh SIMULATOR_UDID APPROVED_ID SUBMISSION_ID REPORT_ID
# Use a dedicated, booted development simulator. Installs the normal Debug build and starts its opt-in read-only check.
set -eu
if [ "$#" -ne 4 ]; then echo "Expected simulator UDID and three development fixture IDs"; exit 1; fi
root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
cd "$root"
xcodebuild -quiet -project Featherway.xcodeproj -scheme Featherway -configuration Debug -destination "platform=iOS Simulator,id=$1" -derivedDataPath "$scratch/build" build
bundle=com.huntermade.featherway
xcrun simctl install "$1" "$scratch"/build/Build/Products/Debug-iphonesimulator/Featherway.app
run="$(uuidgen)"
SIMCTL_CHILD_FEATHERWAY_PRIVACY_CHECK=1 SIMCTL_CHILD_ApprovedSighting="$2" SIMCTL_CHILD_SightingSubmission="$3" SIMCTL_CHILD_SightingReport="$4" SIMCTL_CHILD_PrivacyRun="$run" xcrun simctl launch --terminate-running-process "$1" "$bundle"
output="$(xcrun simctl get_app_container "$1" "$bundle" data)/Library/Caches/$run"
for n in {1..60}; do
    if [ -f "$output" ]; then
        cat "$output"; echo
        grep -qx 'ApprovedSighting readable' "$output"
        for type in SightingSubmission SightingReport; do
            grep -Eq "^$type (denied|not visible|authentication required)$" "$output"
        done
        exit 0
    fi
    sleep 1
done
echo "Privacy check timed out"
exit 1
