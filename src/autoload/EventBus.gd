extends Node
## 전역 시그널 허브. world(3D)와 ui(2D)는 서로를 직접 참조하지 않고 이곳을 통해 통신한다.

## 마우스가 필지 위에 올라감 ("" = 없음)
signal lot_hovered(lot_id: String)
## 필지 선택됨
signal lot_selected(lot_id: String)
## 선택 해제
signal selection_cleared

## 게임 상태가 바뀜 (커맨드 성공, 시간 경과 처리, 불러오기)
signal state_changed
## 게임 이벤트 (CommandResult.events / tick 이벤트). 예: {"type": "construction_completed", "lot_id": ...}
signal game_event(event: Dictionary)
## 짧은 알림. kind: "info" | "success" | "error"
signal toast(text: String, kind: String)
## 부재 중 결과 요약 (불러오기 직후). GameService.offline_report 와 같은 형식
signal offline_report(report: Dictionary)
## UI 가 특정 필지를 선택하고 카메라를 옮겨 달라고 요청 (자산 목록 등에서)
signal select_lot_requested(lot_id: String)
