extends Node
## 전역 시그널 허브. world(3D)와 ui(2D)는 서로를 직접 참조하지 않고 이곳을 통해 통신한다.

## 마우스가 필지 위에 올라감 ("" = 없음)
signal lot_hovered(lot_id: String)
## 필지 선택됨
signal lot_selected(lot_id: String)
## 선택 해제
signal selection_cleared
## 개발용 메시지 (디버그 오버레이에 표시)
signal dev_message(text: String)
## 개발용 건물 미리보기 변경 (building_type "" = 제거)
signal dev_preview_changed(lot_id: String, building_type: String, level: int)
