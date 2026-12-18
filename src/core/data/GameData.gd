class_name GameData
extends RefCounted
## 모든 밸런스/설정 데이터를 담는 컨테이너. Node에 의존하지 않으므로 테스트에서 직접 생성 가능.
## 런타임에서는 DataRegistry 오토로드가 하나의 인스턴스를 보유한다.

const DEFAULT_DIR := "res://data"

var economy: Dictionary = {}
var buildings: Dictionary = {}  # id -> Dictionary
var building_order: Array[String] = []
var districts: Dictionary = {}  # id -> Dictionary
var lots: Array = []
var lots_by_id: Dictionary = {}
var visuals: Dictionary = {}  # building id -> Dictionary
var visual_rules: Dictionary = {}
var graphics: Dictionary = {}
## 퀘스트·일일 미션·출석 (data/quests/quests.json)
var quests: Dictionary = {}
var load_errors: PackedStringArray = PackedStringArray()
var _layouts: Dictionary = {}


static func load_from_dir(dir: String = DEFAULT_DIR) -> GameData:
	var d := GameData.new()
	d.economy = d._load_dict(dir + "/balance/economy.json")
	var b := d._load_dict(dir + "/balance/buildings.json")
	for entry in b.get("buildings", []):
		d.buildings[str(entry.id)] = entry
		d.building_order.append(str(entry.id))
	var ds := d._load_dict(dir + "/balance/districts.json")
	for entry in ds.get("districts", []):
		d.districts[str(entry.id)] = entry
	var ls := d._load_dict(dir + "/balance/lots.json")
	d.lots = ls.get("lots", [])
	for entry in d.lots:
		d.lots_by_id[str(entry.id)] = entry
	var v := d._load_dict(dir + "/balance/building_visuals.json")
	d.visuals = v.get("visuals", {})
	d.visual_rules = v.get("rules", {})
	d.graphics = d._load_dict(dir + "/config/graphics.json")
	d.quests = d._load_dict(dir + "/quests/quests.json")
	return d


func tutorial() -> Array:
	return quests.get("tutorial", [])


func _load_dict(path: String) -> Dictionary:
	var data = JsonData.load_file(path)
	if data is Dictionary:
		return data
	load_errors.append("failed to load %s" % path)
	return {}


func get_building(id: String) -> Dictionary:
	return buildings.get(id, {})


func get_lot(id: String) -> Dictionary:
	return lots_by_id.get(id, {})


func get_visual(building_id: String) -> Dictionary:
	return visuals.get(building_id, {})


func get_layout(district_id: String) -> CityLayout:
	if not _layouts.has(district_id):
		if not districts.has(district_id):
			return null
		_layouts[district_id] = CityLayout.from_data(districts[district_id], lots)
	return _layouts[district_id]


## 참조 무결성과 값 범위 검증. 오류 목록 반환 (비어 있으면 정상).
func validate() -> PackedStringArray:
	var errors := PackedStringArray(load_errors)
	var max_level := int(economy.get("max_level", 10))
	var mult: Array = economy.get("level_mult", [])
	if mult.size() != max_level:
		errors.append("economy.level_mult must have %d entries" % max_level)
	for i in range(1, mult.size()):
		if float(mult[i]) <= float(mult[i - 1]):
			errors.append("economy.level_mult must be strictly increasing (index %d)" % i)
	for key in ["starting_cash", "rent_time_scale", "offline_cap_hours", "upgrade_cost_ratio", "upgrade_cost_growth"]:
		if float(economy.get(key, 0)) <= 0:
			errors.append("economy.%s must be > 0" % key)
	for id in building_order:
		var b: Dictionary = buildings[id]
		for key in ["construction_cost", "min_area_sqm", "build_time_sec", "base_rent_per_hour"]:
			if float(b.get(key, 0)) <= 0:
				errors.append("building %s: %s must be > 0" % [id, key])
		if str(b.get("name", "")) == "":
			errors.append("building %s: missing name" % id)
		var vis := get_visual(id)
		if vis.is_empty():
			errors.append("building %s: missing visual spec" % id)
		else:
			var floors: Array = vis.get("floors", [])
			if floors.size() != max_level:
				errors.append("visual %s: floors must have %d entries" % [id, max_level])
			for i in range(1, floors.size()):
				if int(floors[i]) < int(floors[i - 1]):
					errors.append("visual %s: floors must not decrease (index %d)" % [id, i])
	for lot in lots:
		var lid := str(lot.get("id", "?"))
		if not districts.has(str(lot.get("district", ""))):
			errors.append("lot %s: unknown district %s" % [lid, lot.get("district", "")])
		if int(lot.get("price", 0)) <= 0:
			errors.append("lot %s: price must be > 0" % lid)
		var ml := int(lot.get("max_level", 0))
		if ml < 1 or ml > max_level:
			errors.append("lot %s: max_level out of range" % lid)
		for t in lot.get("allowed_types", []):
			if not buildings.has(str(t)):
				errors.append("lot %s: unknown building type %s" % [lid, t])
			elif float(lot.get("area_sqm", 0)) < float(buildings[str(t)].min_area_sqm):
				errors.append("lot %s: area too small for %s" % [lid, t])
	for did in districts:
		var layout := get_layout(did)
		for e in layout.validate():
			errors.append("district %s: %s" % [did, e])
	var known_features := ["sell", "rebuild"]
	for g in economy.get("company_grades", []):
		for f in g.get("features", []):
			if not known_features.has(str(f)):
				errors.append("company grade %s: unknown feature %s" % [g.get("grade"), f])
		var tm := float(g.get("perks", {}).get("time_mult", 1.0))
		if tm <= 0.0 or tm > 1.0:
			errors.append("company grade %s: time_mult must be in (0, 1]" % g.get("grade"))
	var seen := {}
	for q in tutorial():
		var qid := str(q.get("id", ""))
		if qid == "" or seen.has(qid):
			errors.append("quest: missing or duplicate id %s" % qid)
		seen[qid] = true
		var c: Dictionary = q.get("condition", {})
		if c.is_empty():
			errors.append("quest %s: missing condition" % qid)
		for key in ["building_type"]:
			if c.has(key) and not buildings.has(str(c[key])):
				errors.append("quest %s: unknown building %s" % [qid, c[key]])
		for t in c.get("building_type_any", []):
			if not buildings.has(str(t)):
				errors.append("quest %s: unknown building %s" % [qid, t])
		if int(q.get("reward", {}).get("cash", 0)) <= 0:
			errors.append("quest %s: reward.cash must be > 0" % qid)
	var daily: Dictionary = quests.get("daily", {})
	if (daily.get("templates", []) as Array).size() < int(daily.get("count", 3)):
		errors.append("daily: fewer templates than count")
	if (quests.get("attendance", {}).get("reward_hours", []) as Array).size() != 7:
		errors.append("attendance: reward_hours must have 7 entries")
	var presets: Dictionary = graphics.get("presets", {})
	for key in ["low", "medium", "high"]:
		if not presets.has(key):
			errors.append("graphics: missing preset %s" % key)
	return errors
