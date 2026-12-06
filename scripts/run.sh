#!/bin/bash
# Builds and opens Deep Breath. If it is already running, quits it first.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/build-app.sh
osascript -e 'tell application id "local.deepbreath.DeepBreath" to quit' >/dev/null 2>&1 || true
sleep 1
open "build/Deep Breath.app"
