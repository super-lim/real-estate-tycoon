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


# --- 회사 등급 혜택·기능 (economy.json company_grades[].perks / features, 누적 적용) ---

## 현재 등급까지 열린 기능인가 ("sell", "rebuild")
static func has_feature(state: PlayerState, data: GameData, feature: String) -> bool:
	return feature_grade(data, feature) <= state.company_grade


## 기능이 열리는 등급 (없으면 99)
static func feature_grade(data: GameData, feature: String) -> int:
	for g in data.economy.get("company_grades", []):
		if (g.get("features", []) as Array).has(feature):
			return int(g.grade)
	return 99


static func max_jobs(state: PlayerState, data: GameData) -> int:
	var n := int(data.economy.get("max_concurrent_jobs", 1))
	for g in data.economy.get("company_grades", []):
		if int(g.grade) <= state.company_grade:
			n += int(g.get("perks", {}).get("job_slots", 0))
	return n


## 건설·업그레이드 시간 배수 (1.0 = 기본)
static func time_mult(state: PlayerState, data: GameData) -> float:
	var m := 1.0
	for g in data.economy.get("company_grades", []):
		if int(g.grade) <= state.company_grade:
			m *= float(g.get("perks", {}).get("time_mult", 1.0))
	return m


static func build_time(state: PlayerState, data: GameData, building_id: String) -> int:
	return maxi(1, roundi(float(data.get_building(building_id).get("build_time_sec", 0)) * time_mult(state, data)))


static func upgrade_time(state: PlayerState, data: GameData, building_id: String, level: int) -> int:
	return maxi(1, roundi(UpgradeMath.time_sec(data, building_id, level) * time_mult(state, data)))


## 등급 혜택 설명 (UI 용)
static func perk_text(g: Dictionary) -> String:
	var parts := PackedStringArray()
	for f in g.get("features", []):
		parts.append({"sell": "매각", "rebuild": "재건축"}.get(str(f), str(f)))
	var pk: Dictionary = g.get("perks", {})
	if int(pk.get("job_slots", 0)) > 0:
		parts.append("건설 슬롯 +%d" % int(pk.job_slots))
	if pk.has("time_mult"):
		parts.append("건설·업그레이드 시간 −%d%%" % roundi((1.0 - float(pk.time_mult)) * 100.0))
	return ", ".join(parts)


## 다음 등급까지 진행률 0~1 (최고 등급이면 1)
static func next_grade_progress(state: PlayerState, data: GameData) -> float:
	var nxt := next_grade(data, state.company_grade)
	if nxt.is_empty():
		return 1.0
	var cur := float(grade_info(data, state.company_grade).get("min_total_assets", 0))
	return clampf((total_assets(state, data) - cur) / maxf(1.0, float(nxt.min_total_assets) - cur), 0.0, 1.0)
