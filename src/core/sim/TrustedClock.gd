class_name TrustedClock
extends RefCounted
## 단조 증가하는 게임 시각 (unix 초).
## 시스템 시계가 뒤로 가면(시간 조작) 마지막 신뢰 시각에 고정한다.
## 시계를 앞으로 돌리는 조작은 로컬에서 막을 수 없으므로 8단계 서버 시각으로 해결한다 (TECHNICAL_ARCHITECTURE §5).

const ROLLBACK_TOLERANCE := 5

var last_trusted: int = 0
## 개발용 시간 이동 / 서버 시각 보정 (초)
var offset: int = 0
## 역행이 새로 시작될 때 한 번만 true 가 된다 (읽은 쪽이 false 로 되돌림)
var rollback_detected: bool = false
var _in_rollback := false
var _source: Callable


func _init(source: Callable = Callable()) -> void:
	_source = source if source.is_valid() else func() -> float: return Time.get_unix_time_from_system()


func now() -> int:
	var t := int(floor(float(_source.call()))) + offset
	if t < last_trusted - ROLLBACK_TOLERANCE:
		if not _in_rollback:
			rollback_detected = true
			_in_rollback = true
	elif t >= last_trusted:
		_in_rollback = false
	last_trusted = maxi(last_trusted, t)
	return last_trusted


## UI 보간용 소수점 시각 (상태 변경에 사용 금지)
func now_precise() -> float:
	return maxf(float(_source.call()) + offset, float(last_trusted))


## 새 게임: 신뢰 시각을 현재 실제 시각으로 재설정 (개발용 시간 이동도 초기화)
func reset(clear_offset: bool) -> void:
	if clear_offset:
		offset = 0
	last_trusted = int(floor(float(_source.call()))) + offset
	rollback_detected = false
	_in_rollback = false
