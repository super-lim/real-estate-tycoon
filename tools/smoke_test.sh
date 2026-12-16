#!/usr/bin/env bash
# 메인 씬을 헤드리스로 N 프레임 실행하고 스크립트 오류가 없는지 확인한다.
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
out="$("$GODOT" --headless --path . -- --save-slot=test_smoke --quit-after-frames="${1:-60}" 2>&1)"
echo "$out" | grep -vE "^$"
if echo "$out" | grep -qE "SCRIPT ERROR|^ERROR:"; then
  echo "✗ smoke test failed"; exit 1
fi
echo "✓ smoke test passed"
