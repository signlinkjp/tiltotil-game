#!/usr/bin/env bash
# Usage: bash tools/verify_qa_features.sh /path/normal.pck /path/deviceQA.pck
set -euo pipefail
GODOT="${GODOT:-godot}"
here="$(cd "$(dirname "$0")" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
normal="$(realpath "$1")"
qa="$(realpath "$2")"
(cd "$tmp"; XDG_DATA_HOME="$tmp/normal-data" "$GODOT" --headless --main-pack "$normal" --script "$here/qa_feature_probe.gd" -- normal)
(cd "$tmp"; XDG_DATA_HOME="$tmp/qa-data" "$GODOT" --headless --main-pack "$qa" --script "$here/qa_feature_probe.gd" -- qa)
