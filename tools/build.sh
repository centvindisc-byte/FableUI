#!/usr/bin/env bash
# Concatenate src/*.lua (in filename order) into Library.lua, the file the loadstring URL serves.
set -euo pipefail
cd "$(dirname "$0")/.."
out="Library.lua"
: > "$out"
for f in src/*.lua; do
  printf -- '-- ==== %s ====\n' "$(basename "$f")" >> "$out"
  cat "$f" >> "$out"
  printf '\n' >> "$out"
done
mkdir -p build
cp "$out" build/FableUI_test.lua
if command -v luau-analyze >/dev/null 2>&1; then
  luau-analyze "$out" || echo "luau-analyze reported issues"
fi
echo "Built $out ($(wc -l < "$out") lines)"
