#!/usr/bin/env bash
# shellcheck source=Scripts/common.sh
source "$(dirname "$0")/common.sh"
require xcodegen "Install with: brew install xcodegen"
xcodegen generate
