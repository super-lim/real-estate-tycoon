class_name RentMath
extends RefCounted
## 임대 관련 공식 (ECONOMY_BALANCE.md §3). 3단계에서는 예상치 표시에, 4단계에서 실제 정산에 사용.


static func occupancy(data: GameData, lot: Dictionary) -> float:
	var e := data.economy
	var district: Dictionary = data.districts.get(str(lot.get("district", "")), {})
	var occ := float(e.get("base_occupancy", 0.9)) * float(lot.get("demand", 1.0)) * float(district.get("demand_index", 1.0))
	return clampf(occ, float(e.get("occupancy_min", 0.4)), float(e.get("occupancy_max", 0.98)))


static func level_mult(data: GameData, level: int) -> float:
	var m: Array = data.economy.get("level_mult", [1.0])
	return float(m[clampi(level, 1, m.size()) - 1])


## 만실 기준 시간당 임대료 (rent_time_scale 반영)
static func base_per_hour(data: GameData, building_id: String, level: int) -> float:
	var b := data.get_building(building_id)
	return float(b.get("base_rent_per_hour", 0)) * float(data.economy.get("rent_time_scale", 1)) * level_mult(data, level)


static func gross_per_hour(data: GameData, lot: Dictionary, building_id: String, level: int) -> float:
	return base_per_hour(data, building_id, level) * occupancy(data, lot)


## 유지비는 입주율과 무관한 고정비
static func maintenance_per_hour(data: GameData, building_id: String, level: int) -> float:
	return base_per_hour(data, building_id, level) * float(data.economy.get("maintenance_ratio", 0.0))


static func net_per_hour(data: GameData, lot: Dictionary, building_id: String, level: int) -> float:
	return gross_per_hour(data, lot, building_id, level) - maintenance_per_hour(data, building_id, level)


## 건설비 회수 시간 (토지비 제외). 순수익이 0 이하면 INF.
static func payback_hours(data: GameData, lot: Dictionary, building_id: String) -> float:
	var net := net_per_hour(data, lot, building_id, 1)
	if net <= 0.0:
		return INF
	return float(data.get_building(building_id).get("construction_cost", 0)) / net
