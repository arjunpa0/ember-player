#!/bin/zsh
# Runs all tests. The command-line tools alone lack the macro plugins, so use full Xcode.
set -euo pipefail
cd "$(dirname "$0")"
[[ -d /Applications/Xcode.app/Contents/Developer ]] && export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
swift test "$@"
