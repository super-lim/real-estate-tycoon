class_name Progression
extends RefCounted
## 자산 평가, 회사 등급, 건물 해금 판정.


static func land_value(data: GameData, lot_id: String) -> int:
	return int(float(data.get_lot(lot_id).get("price", 0)) * float(data.economy.get("land_value_ratio", 1.0)))


static func building_value(data: GameData, b: BuildingState) -> int:
	if b == null:
		return 0
	return int(float(b.invested_total) * float(data.economy.get("book_value_ratio", 0.9)))


## 총자산 = 현금 + 토지가치 + 건물 장부가치 + 미수령 임대료
static func total_assets(state: PlayerState, data: GameData) -> int:
	var total := state.cash
	for id in state.lots:
		var l: LotState = state.lots[id]
		total += land_value(data, id) + building_value(data, l.building)
		if l.building != null:
			total += l.building.rent_buffer
	return total


static func grade_for_assets(data: GameData, assets: int) -> int:
	var grade := 1
	for g in data.economy.get("company_grades", []):
		if assets >= int(g.min_total_assets):
			grade = maxi(grade, int(g.grade))
	return grade


static func grade_info(data: GameData, grade: int) -> Dictionary:
	for g in data.economy.get("company_grades", []):
		if int(g.grade) == grade:
			return g
	return {"grade": grade, "name": "등급 %d" % grade, "min_total_assets": 0}


## 다음 등급 정보 (없으면 빈 Dictionary)
static func next_grade(data: GameData, grade: int) -> Dictionary:
	for g in data.economy.get("company_grades", []):
		if int(g.grade) == grade + 1:
			return g
	return {}


## 건물 해금 판정. { "unlocked": bool, "error": ErrorCodes, "params": Dictionary }
static func unlock_status(state: PlayerState, data: GameData, building_id: String) -> Dictionary:
	var unlock: Dictionary = data.get_building(building_id).get("unlock", {})
	if unlock.has("company_grade") and state.company_grade < int(unlock.company_grade):
		var info := grade_info(data, int(unlock.company_grade))
		return {"unlocked": false, "error": ErrorCodes.GRADE_REQUIRED, "params": {"grade": int(unlock.company_grade), "grade_name": info.get("name", "")}}
	if unlock.has("total_assets") and total_assets(state, data) < int(unlock.total_assets):
		return {"unlocked": false, "error": ErrorCodes.ASSETS_REQUIRED, "params": {"assets": int(unlock.total_assets)}}
	return {"unlocked": true, "error": "", "params": {}}
