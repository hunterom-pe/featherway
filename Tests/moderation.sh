#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
swiftc -module-cache-path "${TMPDIR:-/tmp}/featherway-test-modules" \
  Moderation/{Review,Cloud,Desk}.swift Tests/ModerationChecks.swift -o "$scratch/check"
"$scratch/check" "$scratch"
