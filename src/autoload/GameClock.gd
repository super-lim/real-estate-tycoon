extends Node
## 게임 시각 제공자. 모든 경제 판정은 GameClock.now() 를 사용한다 (Time 직접 호출 금지).

var clock := TrustedClock.new()


func now() -> int:
	return clock.now()


func now_precise() -> float:
	return clock.now_precise()


## 저장된 마지막 신뢰 시각 복원 (시계 역행 감지 기준)
func restore(last_trusted: int) -> void:
	clock.last_trusted = maxi(clock.last_trusted, last_trusted)


## 개발용: 시간을 앞으로 이동. 릴리스 빌드에서는 무시.
func dev_advance(seconds: int) -> void:
	if OS.is_debug_build():
		clock.offset += seconds


func reset_for_new_game() -> void:
	clock.reset(OS.is_debug_build())
