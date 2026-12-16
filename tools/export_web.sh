#!/usr/bin/env bash
# 웹 빌드 생성 → build/web/index.html  (사용법: tools/export_web.sh [debug|release])
# 필요: Godot 4.5.1 웹 내보내기 템플릿 (에디터 > 내보내기 템플릿 관리에서 설치)
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
MODE="${1:-debug}"
mkdir -p build/web
"$GODOT" --headless --path . --import >/dev/null 2>&1
"$GODOT" --headless --path . "--export-$MODE" "Web" build/web/index.html
ls -la build/web
echo "로컬 확인: (cd build/web && python3 -m http.server 8060) 후 http://localhost:8060 접속"
