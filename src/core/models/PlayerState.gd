class_name PlayerState
extends RefCounted
## 플레이어 전체 저장 상태 (로컬 저장 / 향후 서버 저장의 기준 형식).

var cash: int = 0
var premium: int = 0
## 지금까지 달성한 최고 회사 등급 (내려가지 않음)
var company_grade: int = 1
var lots: Dictionary = {}  # lot_id -> LotState
## 누적 통계. lots_bought, lots_sold, buildings_started, buildings_completed, buildings_rebuilt,
## upgrades_started, upgrades_completed, rent_collected, collect_actions, total_spent, sale_proceeds, quest_rewards
var stats: Dictionary = {}
## 튜토리얼 진행: 다음에 받을 퀘스트의 순번 (0부터)
var tutorial_index: int = 0
## 오늘의 일일 미션 { day, missions: [{id, title, stat, target, reward}], baseline: {stat: 값}, claimed: [bool], bonus_reward, bonus_claimed }
var daily: Dictionary = {}
## 출석 { last_day, count } — count = 지금까지 받은 칸 수 (7일 주기)
var attendance: Dictionary = {}
var created_at: int = 0
## 마지막으로 신뢰한 시각 (시계 역행 감지용)
var last_trusted_time: int = 0


static func new_game(data: GameData, now: int) -> PlayerState:
	var s := PlayerState.new()
	s.cash = int(data.economy.get("starting_cash", 0))
	s.premium = int(data.economy.get("starting_premium", 0))
	s.created_at = now
	s.last_trusted_time = now
	Quests.ensure_daily(s, data, now)
	return s


func owns(lot_id: String) -> bool:
	return lots.has(lot_id)


func get_lot(lot_id: String) -> LotState:
	return lots.get(lot_id)


func active_jobs() -> int:
	var n := 0
	for l in lots.values():
		if l.building != null and l.building.is_busy():
			n += 1
	return n


func add_stat(key: String, amount: int = 1) -> void:
	stats[key] = int(stats.get(key, 0)) + amount


func to_dict() -> Dictionary:
	var lot_dicts := {}
	for id in lots:
		lot_dicts[id] = lots[id].to_dict()
	return {
		"cash": cash, "premium": premium, "company_grade": company_grade,
		"lots": lot_dicts, "stats": stats.duplicate(), "created_at": created_at,
		"last_trusted_time": last_trusted_time,
		"tutorial_index": tutorial_index, "daily": daily.duplicate(true), "attendance": attendance.duplicate(),
	}


static func from_dict(d: Dictionary) -> PlayerState:
	var s := PlayerState.new()
	s.cash = int(d.get("cash", 0))
	s.premium = int(d.get("premium", 0))
	s.company_grade = int(d.get("company_grade", 1))
	var ld: Dictionary = d.get("lots", {})
	for id in ld:
		s.lots[str(id)] = LotState.from_dict(ld[id])
	var st: Dictionary = d.get("stats", {})
	for k in st:
		s.stats[str(k)] = int(st[k])
	s.created_at = int(d.get("created_at", 0))
	s.last_trusted_time = int(d.get("last_trusted_time", 0))
	s.tutorial_index = int(d.get("tutorial_index", 0))
	var dl = d.get("daily", {})
	if dl is Dictionary:
		s.daily = _ints(dl.duplicate(true))
	var at = d.get("attendance", {})
	if at is Dictionary and not at.is_empty():
		s.attendance = {"last_day": int(at.get("last_day", -1)), "count": int(at.get("count", 0))}
	return s


## JSON 은 숫자를 float 로 돌려주므로 일일 미션의 정수 값을 int 로 되돌린다
static func _ints(d: Dictionary) -> Dictionary:
	if d.is_empty():
		return d
	d["day"] = int(d.get("day", -1))
	d["bonus_reward"] = int(d.get("bonus_reward", 0))
	var base: Dictionary = d.get("baseline", {})
	for k in base:
		base[k] = int(base[k])
	for m in d.get("missions", []):
		m["target"] = int(m.get("target", 1))
		m["reward"] = int(m.get("reward", 0))
	return d
