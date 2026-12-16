class_name BuildingState
extends RefCounted
## 필지 위 건물 하나의 저장 상태. 파생 값(남은 시간 등)은 저장하지 않는다.

const STATUS_CONSTRUCTING := "constructing"
const STATUS_OPERATING := "operating"
## 업그레이드 중: 현재 레벨로 임대는 계속 발생, 완료 시 level + 1
const STATUS_UPGRADING := "upgrading"

var building_type: String = ""
var level: int = 1
var status: String = STATUS_CONSTRUCTING
var job_started_at: int = 0
var job_ends_at: int = 0
## 임대 정산 기준 시각 (준공 시각부터 시작)
var rent_settled_at: int = 0
## 미수령 임대료 (원). 상한 = 시간당 순임대 × offline_cap_hours
var rent_buffer: int = 0
## 1원 미만 끝수 (Settlement.UNITS_PER_WON 단위)
var rent_carry_milli: int = 0
## 누적 투자액 (건설비 + 업그레이드비). 가치 산정·매각에 사용.
var invested_total: int = 0


## 공사 또는 업그레이드 중 (건설 슬롯 사용)
func is_busy() -> bool:
	return status != STATUS_OPERATING


func is_constructing() -> bool:
	return status == STATUS_CONSTRUCTING


func is_upgrading() -> bool:
	return status == STATUS_UPGRADING


func to_dict() -> Dictionary:
	return {
		"building_type": building_type, "level": level, "status": status,
		"job_started_at": job_started_at, "job_ends_at": job_ends_at,
		"rent_settled_at": rent_settled_at, "rent_buffer": rent_buffer,
		"rent_carry_milli": rent_carry_milli, "invested_total": invested_total,
	}


static func from_dict(d: Dictionary) -> BuildingState:
	var b := BuildingState.new()
	b.building_type = str(d.get("building_type", ""))
	b.level = int(d.get("level", 1))
	b.status = str(d.get("status", STATUS_OPERATING))
	b.job_started_at = int(d.get("job_started_at", 0))
	b.job_ends_at = int(d.get("job_ends_at", 0))
	b.rent_settled_at = int(d.get("rent_settled_at", 0))
	b.rent_buffer = int(d.get("rent_buffer", 0))
	b.rent_carry_milli = int(d.get("rent_carry_milli", 0))
	b.invested_total = int(d.get("invested_total", 0))
	return b
