#!/usr/bin/env bash
# Compatibility wrapper: the default brand is Darky.
# Use tools/ios-build-brand.sh virage for the Virage IPA.

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
exec "$ROOT_DIR/tools/ios-build-brand.sh" darky "$@"
