#!/usr/bin/env bash
# Usage: bash tools/verify_packs.sh /absolute/path/android.pck /absolute/path/ios.pck
set -euo pipefail
GODOT="${GODOT:-godot}"
here="$(cd "$(dirname "$0")" && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cat >"$tmp/project.godot" <<'EOP'
config_version=5
[application]
config/name="Isolated Pack Check"
[rendering]
renderer/rendering_method="gl_compatibility"
EOP
cp "$here/verify_pack.gd" "$tmp/verify.gd"
for pck in "$@"; do
  abs="$(realpath "$pck")"
  XDG_DATA_HOME="$tmp/data" "$GODOT" --headless --path "$tmp" --script "$tmp/verify.gd" -- "$abs"
done
