#!/usr/bin/env bash
# 자동 테스트 실행 (단위 + 입력 통합). 사용법: tools/run_tests.sh
# 환경변수 GODOT 로 실행 파일 경로를 바꿀 수 있다 (기본: godot).
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
"$GODOT" --headless --path . --import >/dev/null 2>&1   # class_name 캐시 갱신
status=0
for suite in tests/run_tests.gd tests/integration/input_test.gd; do
  echo "=== $suite"
  out="$("$GODOT" --headless --path . -s "$suite" 2>&1)"
  code=$?
  echo "$out" | grep -vE "^$|^Godot Engine"
  if [ $code -ne 0 ] || echo "$out" | grep -q "SCRIPT ERROR"; then
    echo "✗ $suite failed"; status=1
  fi
done
[ $status -eq 0 ] && echo "✓ all tests passed"
exit $status
