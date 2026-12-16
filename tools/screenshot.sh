#!/usr/bin/env bash
# 가상 디스플레이(Xvfb)에서 게임을 실행해 스크린샷을 저장한다 (Linux/CI용).
# 사용법: tools/screenshot.sh <출력.png> [--tod=night] [--quality=high] [--cam=yaw,pitch,dist] [--preview=...] [--select=...]
#         SCENE=res://src/world/showcase/BuildingShowcase.tscn tools/screenshot.sh out.png
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
OUT="$(realpath -m "$1")"; shift
SIZE="${SIZE:-1280x720}"
SCENE_ARG=()
if [ -n "${SCENE:-}" ]; then SCENE_ARG=("$SCENE"); fi
xvfb-run -a -s "-screen 0 ${SIZE}x24" "$GODOT" --path . --rendering-driver opengl3 --audio-driver Dummy \
  --resolution "$SIZE" "${SCENE_ARG[@]}" -- --save-slot=screenshot --screenshot="$OUT" "$@" 2>&1 | grep -E "SCRIPT ERROR|ERROR|screenshot" | grep -v alsa
