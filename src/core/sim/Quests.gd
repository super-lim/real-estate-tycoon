class_name Quests
extends RefCounted
## 튜토리얼 퀘스트 · 일일 미션 · 출석 규칙 (data/quests/quests.json).
## 상태 판정은 PlayerState(통계·보유 현황)만 보고 계산한다 → 서버에서도 같은 결과.
## 보상 수령은 CommandProcessor 의 claim_* 커맨드로만 이루어진다.

const DAY := 86400
const LCG_MOD := 2147483648  # 2^31


## 결정적 난수 (glibc 계열 LCG). box[0] 이 상태.
static func _rand_range(box: Array, lo: int, hi: int) -> int:
	box[0] = (int(box[0]) * 1103515245 + 12345) % LCG_MOD
	return lo + (int(box[0]) >> 8) % (hi - lo + 1)


# --- 조건 ---

## 조건의 [현재값, 목표값]. 진행 바 표시와 달성 판정에 함께 쓴다.
static func progress(state: PlayerState, data: GameData, cond: Dictionary) -> Array[int]:
	if cond.has("stat"):
		return [int(state.stats.get(str(cond.stat), 0)), int(cond.get("min", 1))]
	if cond.has("total_assets"):
		return [Progression.total_assets(state, data), int(cond.total_assets)]
	if cond.has("net_per_hour"):
		return [Settlement.total_net_per_hour(state, data), int(cond.net_per_hour)]
	if cond.has("company_grade"):
		return [state.company_grade, int(cond.company_grade)]
	if cond.has("lots_owned"):
		return [state.lots.size(), int(cond.lots_owned)]
	if cond.has("max_level"):
		var best := 0
		for l in state.lots.values():
			if l.building != null:
				best = maxi(best, l.building.level)
		return [best, int(cond.max_level)]
	if cond.has("building_type") or cond.has("building_type_any"):
		var types: Array = cond.get("building_type_any", [cond.get("building_type", "")])
		for l in state.lots.values():
			if l.building != null and types.has(l.building.building_type):
				return [1, 1]
		return [0, 1]
	return [0, 1]


static func is_met(state: PlayerState, data: GameData, cond: Dictionary) -> bool:
	var p := progress(state, data, cond)
	return p[0] >= p[1]


# --- 튜토리얼 ---

## 지금 진행 중인 튜토리얼 퀘스트 (모두 끝났으면 빈 Dictionary)
static func current_tutorial(state: PlayerState, data: GameData) -> Dictionary:
	var list := data.tutorial()
	return list[state.tutorial_index] if state.tutorial_index < list.size() else {}


# --- 보상 크기 ---

## 시간당 순수익 × hours (최소 min_reward). 성장 단계에 맞는 보상을 주기 위함.
static func reward_for_hours(state: PlayerState, data: GameData, hours: float) -> int:
	return maxi(int(data.quests.get("min_reward", 1000)), roundi(Settlement.total_net_per_hour(state, data) * hours))


# --- 일일 미션 ---

## 일일 초기화 기준 날짜 번호 (기본 한국 시간 자정)
static func day_index(data: GameData, now: int) -> int:
	return floori(float(now + int(data.economy.get("daily_reset_utc_offset_hours", 0)) * 3600) / DAY)


## 다음 초기화까지 남은 초
static func seconds_to_reset(data: GameData, now: int) -> int:
	return (day_index(data, now) + 1) * DAY - int(data.economy.get("daily_reset_utc_offset_hours", 0)) * 3600 - now


## 날짜가 바뀌었으면 오늘의 미션을 만든다. 새로 만들었으면 true.
static func ensure_daily(state: PlayerState, data: GameData, now: int) -> bool:
	var today := day_index(data, now)
	if int(state.daily.get("day", -1)) == today:
		return false
	state.daily = generate_daily(state, data, today)
	return true


## 날짜 + 플레이어 시작 시각으로 시드를 정해 결정적으로 미션을 고른다.
## 난수는 서버(8단계)에서 그대로 재현할 수 있도록 단순 LCG 를 직접 구현해 쓴다.
static func generate_daily(state: PlayerState, data: GameData, today: int) -> Dictionary:
	var cfg: Dictionary = data.quests.get("daily", {})
	var rng := [posmod(today * 7919 + state.created_at, LCG_MOD)]
	var pool: Array = []
	for t in cfg.get("templates", []):
		if _eligible(state, data, str(t.get("requires", ""))):
			pool.append(t)
	var missions: Array = []
	var baseline := {}
	var count := mini(int(cfg.get("count", 3)), pool.size())
	for i in count:
		var t: Dictionary = pool.pop_at(_rand_range(rng, 0, pool.size() - 1))
		var target := 1
		var title := str(t.title)
		if t.has("target_hours"):
			var h: Array = t.target_hours
			target = maxi(1000, roundi(Settlement.total_net_per_hour(state, data) * _rand_range(rng, int(h[0]), int(h[1]))))
			title = title.replace("{target_money}", "₩" + Format.money_short(target))
		else:
			var r: Array = t.get("target", [1, 1])
			target = _rand_range(rng, int(r[0]), int(r[1]))
			title = title.replace("{target}", str(target))
		var stat := str(t.stat)
		baseline[stat] = int(state.stats.get(stat, 0))
		missions.append({"id": str(t.id), "title": title, "stat": stat, "target": target,
			"reward": reward_for_hours(state, data, float(t.get("reward_hours", 0.5)))})
	return {"day": today, "missions": missions, "baseline": baseline, "claimed": missions.map(func(_m): return false),
		"bonus_reward": reward_for_hours(state, data, float(cfg.get("all_clear_reward_hours", 1.0))), "bonus_claimed": false}


static func _eligible(state: PlayerState, data: GameData, requires: String) -> bool:
	match requires:
		"unowned_lot":
			return state.lots.size() < data.lots.size()
		"upgradable":
			for id in state.lots:
				var b: BuildingState = state.lots[id].building
				if b != null and b.level < UpgradeMath.max_level(data, data.get_lot(id)):
					return true
			return false
		"buildable":
			# 빈 땅이 있거나 살 땅이 있을 때만 (재건축을 강요하지 않는다)
			if state.lots.size() < data.lots.size():
				return true
			for l in state.lots.values():
				if l.building == null:
					return true
			return false
	return true


## 미션 i 의 [현재값, 목표값]
static func mission_progress(state: PlayerState, i: int) -> Array[int]:
	var m: Dictionary = state.daily.missions[i]
	var base := int(state.daily.get("baseline", {}).get(m.stat, 0))
	return [mini(int(state.stats.get(m.stat, 0)) - base, int(m.target)), int(m.target)]


static func mission_done(state: PlayerState, i: int) -> bool:
	var p := mission_progress(state, i)
	return p[0] >= p[1]


static func all_missions_claimed(state: PlayerState) -> bool:
	var claimed: Array = state.daily.get("claimed", [])
	return not claimed.is_empty() and claimed.all(func(c): return bool(c))


## 받을 수 있는 보상 수 (HUD 배지용): 튜토리얼 + 미션 + 올클리어 + 출석
static func claimable_count(state: PlayerState, data: GameData, now: int) -> int:
	var n := 0
	var q := current_tutorial(state, data)
	if not q.is_empty() and is_met(state, data, q.condition):
		n += 1
	var missions: Array = state.daily.get("missions", [])
	for i in missions.size():
		if not bool(state.daily.claimed[i]) and mission_done(state, i):
			n += 1
	if all_missions_claimed(state) and not bool(state.daily.get("bonus_claimed", false)):
		n += 1
	if can_claim_attendance(state, data, now):
		n += 1
	return n


# --- 출석 ---

static func can_claim_attendance(state: PlayerState, data: GameData, now: int) -> bool:
	return int(state.attendance.get("last_day", -1)) != day_index(data, now)


## 오늘 받을 출석 칸 (0~6)
static func attendance_slot(state: PlayerState) -> int:
	return int(state.attendance.get("count", 0)) % 7


static func attendance_reward(state: PlayerState, data: GameData, slot: int) -> int:
	var hours: Array = data.quests.get("attendance", {}).get("reward_hours", [0.5])
	return reward_for_hours(state, data, float(hours[clampi(slot, 0, hours.size() - 1)]))
