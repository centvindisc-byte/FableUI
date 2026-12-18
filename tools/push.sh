#!/usr/bin/env bash
# Usage: bash tools/push.sh "commit message" path [path...]
# Builds, runs the test suite, then commits the named paths plus Library.lua to the FableUI repo and pushes.
# Serialised with a lock so parallel helpers never push at the same time.
set -euo pipefail
msg="$1"; shift
src_root="/mnt/project-files/FableUI"
repo="/home/claude/fableui"
exec 9>/tmp/fableui-push.lock
flock 9
cd "$src_root"
bash tools/build.sh >/dev/null
if ! python3 tests/run.py --no-build >/tmp/fableui-test.log 2>&1; then
  echo "TESTS FAILED, nothing pushed. Tail of log:"; tail -30 /tmp/fableui-test.log; exit 1
fi
for p in "$@" Library.lua; do
  mkdir -p "$repo/$(dirname "$p")"
  cp -r "$src_root/$p" "$repo/$(dirname "$p")/"
done
cd "$repo"
git add -- "$@" Library.lua
if git diff --cached --quiet; then echo "Nothing to commit"; exit 0; fi
git commit -qm "$msg

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>"
git -c push.negotiate=true push 2>&1 | tail -1
git log --oneline -1
