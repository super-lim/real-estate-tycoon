class_name CommandProcessor
extends RefCounted
## 게임 규칙의 단일 진입점. 모든 경제 행동은 커맨드(Dictionary)로 표현된다.
##   {"type": "buy_lot", "lot_id": "OLD-01"}
##   {"type": "start_construction", "lot_id": "OLD-01", "building_type": "small_shop"}
##   {"type": "start_upgrade", "lot_id": "OLD-01"}
##   {"type": "collect_rent", "lot_id": "OLD-01"}
##   {"type": "collect_all"}
##   {"type": "sell_lot", "lot_id": "OLD-01"}                              (등급 기능 "sell")
##   {"type": "rebuild", "lot_id": "OLD-01", "building_type": "officetel"}  (등급 기능 "rebuild")
##   {"type": "claim_quest", "quest_id": "T01"}
##   {"type": "claim_daily", "index": 0} / {"type": "claim_daily_bonus"} / {"type": "claim_attendance"}
## 실행 순서: tick(now) 로 시간 경과 반영 → validate → apply.
## 검증 실패 시 커맨드 자체는 상태를 바꾸지 않는다 (tick 에 의한 시간 경과 반영은 유지).
## 8단계에서 같은 규칙을 서버(RPC)에 구현하며, 이 파일과 테스트가 기준이 된다.


## 검증만 수행 (UI 버튼 비활성 사유 표시용). 성공이면 ok=true.
static func check(state: PlayerState, data: GameData, cmd: Dictionary, now: int) -> CommandResult:
	match str(cmd.get("type", "")):
		"buy_lot":
			return _validate_buy_lot(state, data, cmd)
		"start_construction":
			return _validate_start_construction(state, data, cmd)
		"start_upgrade":
			return _validate_start_upgrade(state, data, cmd)
		"collect_rent":
			return _validate_collect_rent(state, data, cmd, now)
		"collect_all":
			return _validate_collect_all(state, data, now)
		"sell_lot":
			return _validate_sell_lot(state, data, cmd)
		"rebuild":
			return _validate_rebuild(state, data, cmd)
		"claim_quest":
			return _validate_claim_quest(state, data, cmd)
		"claim_daily":
			return _validate_claim_daily(state, data, cmd, now)
		"claim_daily_bonus":
			return _validate_claim_daily_bonus(state, data, now)
		"claim_attendance":
			return CommandResult.success() if Quests.can_claim_attendance(state, data, now) else CommandResult.fail(ErrorCodes.ALREADY_CLAIMED)
	return CommandResult.fail(ErrorCodes.UNKNOWN_COMMAND)


static func execute(state: PlayerState, data: GameData, cmd: Dictionary, now: int) -> CommandResult:
	var pre := tick(state, data, now)
	var r := check(state, data, cmd, now)
	if r.ok:
		match str(cmd.type):
			"buy_lot":
				r = _apply_buy_lot(state, data, cmd, now)
			"start_construction":
				r = _apply_start_construction(state, data, cmd, now)
			"start_upgrade":
				r = _apply_start_upgrade(state, data, cmd, now)
			"collect_rent":
				r = _apply_collect_rent(state, data, cmd)
			"collect_all":
				r = _apply_collect_all(state)
			"sell_lot":
				r = _apply_sell_lot(state, data, cmd)
			"rebuild":
				r = _apply_rebuild(state, data, cmd, now)
			"claim_quest":
				r = _apply_claim_quest(state, data)
			"claim_daily":
				r = _apply_claim_daily(state, cmd)
			"claim_daily_bonus":
				r = _apply_claim_daily_bonus(state)
			"claim_attendance":
				r = _apply_claim_attendance(state, data, now)
		# 커맨드 결과로 총자산이 바뀌어 등급이 오를 수 있다
		r.events.append_array(tick(state, data, now))
	var all: Array[Dictionary] = pre.duplicate()
	all.append_array(r.events)
	r.events = all
	return r


## 시간 경과 처리: 공사·업그레이드 완료, 임대 정산, 회사 등급 상승. 발생한 이벤트 목록 반환.
## 같은 now 로 여러 번 불러도 결과가 같다.
static func tick(state: PlayerState, data: GameData, now: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var ids := state.lots.keys()
	ids.sort()
	for id in ids:
		var b: BuildingState = state.lots[id].building
		if b == null:
			continue
		var lot := data.get_lot(id)
		if b.is_constructing() and now >= b.job_ends_at:
			b.status = BuildingState.STATUS_OPERATING
			# 임대는 실제 준공 시각부터 발생 (오프라인 중 준공되어도 정확)
			b.rent_settled_at = b.job_ends_at
			state.add_stat("buildings_completed")
			events.append({"type": "construction_completed", "lot_id": id, "building_type": b.building_type, "at": b.job_ends_at})
		elif b.is_upgrading() and now >= b.job_ends_at:
			# 완료 시각까지는 이전 레벨로 정산, 이후는 새 레벨
			Settlement.accrue(data, lot, b, b.job_ends_at)
			b.level += 1
			b.status = BuildingState.STATUS_OPERATING
			state.add_stat("upgrades_completed")
			events.append({"type": "upgrade_completed", "lot_id": id, "building_type": b.building_type, "level": b.level, "at": b.job_ends_at})
		Settlement.accrue(data, lot, b, now)
	if Quests.ensure_daily(state, data, now):
		events.append({"type": "daily_refreshed", "day": int(state.daily.day)})
	var grade := Progression.grade_for_assets(data, Progression.total_assets(state, data))
	if grade > state.company_grade:
		state.company_grade = grade
		events.append({"type": "grade_up", "grade": grade})
	return events


# --- buy_lot ---

static func _validate_buy_lot(state: PlayerState, data: GameData, cmd: Dictionary) -> CommandResult:
	var lot_id := str(cmd.get("lot_id", ""))
	var lot := data.get_lot(lot_id)
	if lot.is_empty():
		return CommandResult.fail(ErrorCodes.UNKNOWN_LOT)
	if state.owns(lot_id):
		return CommandResult.fail(ErrorCodes.LOT_ALREADY_OWNED)
	var price := int(lot.price)
	if state.cash < price:
		return CommandResult.fail(ErrorCodes.NOT_ENOUGH_CASH, {"short": price - state.cash})
	return CommandResult.success()


static func _apply_buy_lot(state: PlayerState, data: GameData, cmd: Dictionary, now: int) -> CommandResult:
	var lot_id := str(cmd.lot_id)
	var price := int(data.get_lot(lot_id).price)
	var l := LotState.new()
	l.lot_id = lot_id
	l.purchased_at = now
	l.purchase_price = price
	state.lots[lot_id] = l
	state.cash -= price
	state.add_stat("lots_bought")
	state.add_stat("total_spent", price)
	return CommandResult.success([{"type": "lot_purchased", "lot_id": lot_id, "price": price}])


# --- start_construction ---

static func _validate_start_construction(state: PlayerState, data: GameData, cmd: Dictionary) -> CommandResult:
	var lot_id := str(cmd.get("lot_id", ""))
	var type_id := str(cmd.get("building_type", ""))
	var lot := data.get_lot(lot_id)
	if lot.is_empty():
		return CommandResult.fail(ErrorCodes.UNKNOWN_LOT)
	var b := data.get_building(type_id)
	if b.is_empty():
		return CommandResult.fail(ErrorCodes.UNKNOWN_BUILDING)
	if not state.owns(lot_id):
		return CommandResult.fail(ErrorCodes.LOT_NOT_OWNED)
	if not state.get_lot(lot_id).is_empty():
		return CommandResult.fail(ErrorCodes.LOT_NOT_EMPTY)
	if not (lot.get("allowed_types", []) as Array).has(type_id):
		return CommandResult.fail(ErrorCodes.BUILDING_NOT_ALLOWED)
	var unlock := Progression.unlock_status(state, data, type_id)
	if not unlock.unlocked:
		return CommandResult.fail(unlock.error, unlock.params)
	var max_jobs := Progression.max_jobs(state, data)
	if state.active_jobs() >= max_jobs:
		return CommandResult.fail(ErrorCodes.JOB_SLOTS_FULL, {"max": max_jobs})
	var cost := int(b.construction_cost)
	if state.cash < cost:
		return CommandResult.fail(ErrorCodes.NOT_ENOUGH_CASH, {"short": cost - state.cash})
	return CommandResult.success()


static func _apply_start_construction(state: PlayerState, data: GameData, cmd: Dictionary, now: int) -> CommandResult:
	var lot_id := str(cmd.lot_id)
	var type_id := str(cmd.building_type)
	var def := data.get_building(type_id)
	var cost := int(def.construction_cost)
	var b := BuildingState.new()
	b.building_type = type_id
	b.level = 1
	b.status = BuildingState.STATUS_CONSTRUCTING
	b.job_started_at = now
	b.job_ends_at = now + Progression.build_time(state, data, type_id)
	b.invested_total = cost
	b.rent_settled_at = b.job_ends_at
	state.get_lot(lot_id).building = b
	state.cash -= cost
	state.add_stat("buildings_started")
	state.add_stat("total_spent", cost)
	return CommandResult.success([{"type": "construction_started", "lot_id": lot_id, "building_type": type_id, "ends_at": b.job_ends_at}])


# --- start_upgrade ---

static func _validate_start_upgrade(state: PlayerState, data: GameData, cmd: Dictionary) -> CommandResult:
	var lot_id := str(cmd.get("lot_id", ""))
	var lot := data.get_lot(lot_id)
	if lot.is_empty():
		return CommandResult.fail(ErrorCodes.UNKNOWN_LOT)
	if not state.owns(lot_id):
		return CommandResult.fail(ErrorCodes.LOT_NOT_OWNED)
	var b := state.get_lot(lot_id).building
	if b == null:
		return CommandResult.fail(ErrorCodes.NO_BUILDING)
	if b.is_busy():
		return CommandResult.fail(ErrorCodes.BUILDING_BUSY)
	var max_lv := UpgradeMath.max_level(data, lot)
	if b.level >= max_lv:
		return CommandResult.fail(ErrorCodes.MAX_LEVEL, {"max": max_lv})
	var max_jobs := Progression.max_jobs(state, data)
	if state.active_jobs() >= max_jobs:
		return CommandResult.fail(ErrorCodes.JOB_SLOTS_FULL, {"max": max_jobs})
	var cost := UpgradeMath.cost(data, b.building_type, b.level)
	if state.cash < cost:
		return CommandResult.fail(ErrorCodes.NOT_ENOUGH_CASH, {"short": cost - state.cash})
	return CommandResult.success()


static func _apply_start_upgrade(state: PlayerState, data: GameData, cmd: Dictionary, now: int) -> CommandResult:
	var lot_id := str(cmd.lot_id)
	var b := state.get_lot(lot_id).building
	var cost := UpgradeMath.cost(data, b.building_type, b.level)
	b.status = BuildingState.STATUS_UPGRADING
	b.job_started_at = now
	b.job_ends_at = now + Progression.upgrade_time(state, data, b.building_type, b.level)
	b.invested_total += cost
	state.cash -= cost
	state.add_stat("upgrades_started")
	state.add_stat("total_spent", cost)
	return CommandResult.success([{"type": "upgrade_started", "lot_id": lot_id, "building_type": b.building_type, "level": b.level + 1, "cost": cost, "ends_at": b.job_ends_at}])


# --- collect_rent / collect_all ---

static func _validate_collect_rent(state: PlayerState, data: GameData, cmd: Dictionary, now: int) -> CommandResult:
	var lot_id := str(cmd.get("lot_id", ""))
	if data.get_lot(lot_id).is_empty():
		return CommandResult.fail(ErrorCodes.UNKNOWN_LOT)
	if not state.owns(lot_id):
		return CommandResult.fail(ErrorCodes.LOT_NOT_OWNED)
	var b := state.get_lot(lot_id).building
	if b == null:
		return CommandResult.fail(ErrorCodes.NO_BUILDING)
	if Settlement.preview_buffer(data, data.get_lot(lot_id), b, now) <= 0:
		return CommandResult.fail(ErrorCodes.NOTHING_TO_COLLECT)
	return CommandResult.success()


static func _apply_collect_rent(state: PlayerState, data: GameData, cmd: Dictionary) -> CommandResult:
	var lot_id := str(cmd.lot_id)
	var amount := _take_buffer(state, state.get_lot(lot_id))
	state.add_stat("collect_actions")
	return CommandResult.success([{"type": "rent_collected", "lot_id": lot_id, "amount": amount}])


static func _validate_collect_all(state: PlayerState, data: GameData, now: int) -> CommandResult:
	for id in state.lots:
		var b: BuildingState = state.lots[id].building
		if b != null and Settlement.preview_buffer(data, data.get_lot(id), b, now) > 0:
			return CommandResult.success()
	return CommandResult.fail(ErrorCodes.NOTHING_TO_COLLECT)


static func _apply_collect_all(state: PlayerState) -> CommandResult:
	var total := 0
	var count := 0
	var ids := state.lots.keys()
	ids.sort()
	for id in ids:
		var b: BuildingState = state.lots[id].building
		if b != null and b.rent_buffer > 0:
			total += _take_buffer(state, state.lots[id])
			count += 1
	state.add_stat("collect_actions")
	return CommandResult.success([{"type": "rent_collected_all", "amount": total, "count": count}])


static func _take_buffer(state: PlayerState, l: LotState) -> int:
	var b := l.building
	if b == null:
		return 0
	var amount := b.rent_buffer
	b.rent_buffer = 0
	state.cash += amount
	l.rent_collected_total += amount
	state.add_stat("rent_collected", amount)
	return amount


# --- sell_lot (필지+건물 매각) ---

## 매각가 = (토지 가치 + 건물 장부가) × (1 − 거래 비용). 총자산 평가와 같은 기준이라 사고팔아 돈을 불릴 수 없다.
static func sale_price(state: PlayerState, data: GameData, lot_id: String) -> int:
	var l := state.get_lot(lot_id)
	if l == null:
		return 0
	var gross := Progression.land_value(data, lot_id) + Progression.building_value(data, l.building)
	return roundi(gross * (1.0 - float(data.economy.get("sale_fee_ratio", 0.0))))


static func _validate_sell_lot(state: PlayerState, data: GameData, cmd: Dictionary) -> CommandResult:
	var lot_id := str(cmd.get("lot_id", ""))
	if data.get_lot(lot_id).is_empty():
		return CommandResult.fail(ErrorCodes.UNKNOWN_LOT)
	var locked := _feature_check(state, data, "sell")
	if not locked.ok:
		return locked
	if not state.owns(lot_id):
		return CommandResult.fail(ErrorCodes.LOT_NOT_OWNED)
	var b := state.get_lot(lot_id).building
	if b != null and b.is_busy():
		return CommandResult.fail(ErrorCodes.BUILDING_BUSY)
	return CommandResult.success()


static func _apply_sell_lot(state: PlayerState, data: GameData, cmd: Dictionary) -> CommandResult:
	var lot_id := str(cmd.lot_id)
	var l := state.get_lot(lot_id)
	var rent := _take_buffer(state, l)
	var price := sale_price(state, data, lot_id)
	state.cash += price
	state.lots.erase(lot_id)
	state.add_stat("lots_sold")
	state.add_stat("sale_proceeds", price)
	return CommandResult.success([{"type": "lot_sold", "lot_id": lot_id, "price": price, "rent": rent,
		"building_type": l.building.building_type if l.building != null else ""}])


# --- rebuild (철거 후 다른 건물 신축) ---

static func demolish_cost(data: GameData, b: BuildingState) -> int:
	return 0 if b == null else roundi(b.invested_total * float(data.economy.get("demolish_cost_ratio", 0.0)))


static func rebuild_cost(state: PlayerState, data: GameData, lot_id: String, type_id: String) -> int:
	var l := state.get_lot(lot_id)
	return demolish_cost(data, l.building if l != null else null) + int(data.get_building(type_id).get("construction_cost", 0))


static func _validate_rebuild(state: PlayerState, data: GameData, cmd: Dictionary) -> CommandResult:
	var lot_id := str(cmd.get("lot_id", ""))
	var type_id := str(cmd.get("building_type", ""))
	var lot := data.get_lot(lot_id)
	if lot.is_empty():
		return CommandResult.fail(ErrorCodes.UNKNOWN_LOT)
	if data.get_building(type_id).is_empty():
		return CommandResult.fail(ErrorCodes.UNKNOWN_BUILDING)
	var locked := _feature_check(state, data, "rebuild")
	if not locked.ok:
		return locked
	if not state.owns(lot_id):
		return CommandResult.fail(ErrorCodes.LOT_NOT_OWNED)
	var b := state.get_lot(lot_id).building
	if b == null:
		return CommandResult.fail(ErrorCodes.NO_BUILDING)
	if b.is_busy():
		return CommandResult.fail(ErrorCodes.BUILDING_BUSY)
	if b.building_type == type_id:
		return CommandResult.fail(ErrorCodes.SAME_BUILDING)
	if not (lot.get("allowed_types", []) as Array).has(type_id):
		return CommandResult.fail(ErrorCodes.BUILDING_NOT_ALLOWED)
	var unlock := Progression.unlock_status(state, data, type_id)
	if not unlock.unlocked:
		return CommandResult.fail(unlock.error, unlock.params)
	var max_jobs := Progression.max_jobs(state, data)
	if state.active_jobs() >= max_jobs:
		return CommandResult.fail(ErrorCodes.JOB_SLOTS_FULL, {"max": max_jobs})
	var cost := rebuild_cost(state, data, lot_id, type_id)
	if state.cash < cost:
		return CommandResult.fail(ErrorCodes.NOT_ENOUGH_CASH, {"short": cost - state.cash})
	return CommandResult.success()


static func _apply_rebuild(state: PlayerState, data: GameData, cmd: Dictionary, now: int) -> CommandResult:
	var lot_id := str(cmd.lot_id)
	var type_id := str(cmd.building_type)
	var l := state.get_lot(lot_id)
	var old := l.building
	var rent := _take_buffer(state, l)
	var demolish := demolish_cost(data, old)
	state.cash -= demolish
	state.add_stat("total_spent", demolish)
	l.building = null
	var r := _apply_start_construction(state, data, {"lot_id": lot_id, "building_type": type_id}, now)
	state.add_stat("buildings_rebuilt")
	var events: Array[Dictionary] = [{"type": "building_rebuilt", "lot_id": lot_id, "old_type": old.building_type,
		"old_level": old.level, "building_type": type_id, "demolish_cost": demolish, "rent": rent}]
	events.append_array(r.events)
	return CommandResult.success(events)


# --- 퀘스트·미션·출석 ---

static func _validate_claim_quest(state: PlayerState, data: GameData, cmd: Dictionary) -> CommandResult:
	var q := Quests.current_tutorial(state, data)
	if q.is_empty() or str(q.id) != str(cmd.get("quest_id", "")):
		return CommandResult.fail(ErrorCodes.QUEST_NOT_ACTIVE)
	if not Quests.is_met(state, data, q.condition):
		return CommandResult.fail(ErrorCodes.QUEST_NOT_DONE)
	return CommandResult.success()


static func _apply_claim_quest(state: PlayerState, data: GameData) -> CommandResult:
	var q := Quests.current_tutorial(state, data)
	var reward := int(q.reward.cash)
	_give(state, reward)
	state.tutorial_index += 1
	return CommandResult.success([{"type": "quest_claimed", "quest_id": str(q.id), "title": str(q.title), "reward": reward}])


static func _validate_claim_daily(state: PlayerState, data: GameData, cmd: Dictionary, now: int) -> CommandResult:
	var i := int(cmd.get("index", -1))
	var missions: Array = state.daily.get("missions", [])
	if i < 0 or i >= missions.size():
		return CommandResult.fail(ErrorCodes.QUEST_NOT_ACTIVE)
	if bool(state.daily.claimed[i]):
		return CommandResult.fail(ErrorCodes.ALREADY_CLAIMED)
	if not Quests.mission_done(state, i):
		return CommandResult.fail(ErrorCodes.QUEST_NOT_DONE)
	return CommandResult.success()


static func _apply_claim_daily(state: PlayerState, cmd: Dictionary) -> CommandResult:
	var i := int(cmd.index)
	var m: Dictionary = state.daily.missions[i]
	state.daily.claimed[i] = true
	_give(state, int(m.reward))
	return CommandResult.success([{"type": "daily_claimed", "index": i, "title": str(m.title), "reward": int(m.reward)}])


static func _validate_claim_daily_bonus(state: PlayerState, data: GameData, now: int) -> CommandResult:
	if state.daily.is_empty():
		return CommandResult.fail(ErrorCodes.QUEST_NOT_ACTIVE)
	if bool(state.daily.get("bonus_claimed", false)):
		return CommandResult.fail(ErrorCodes.ALREADY_CLAIMED)
	if not Quests.all_missions_claimed(state):
		return CommandResult.fail(ErrorCodes.QUEST_NOT_DONE)
	return CommandResult.success()


static func _apply_claim_daily_bonus(state: PlayerState) -> CommandResult:
	state.daily.bonus_claimed = true
	var reward := int(state.daily.get("bonus_reward", 0))
	_give(state, reward)
	return CommandResult.success([{"type": "daily_bonus_claimed", "reward": reward}])


static func _apply_claim_attendance(state: PlayerState, data: GameData, now: int) -> CommandResult:
	var slot := Quests.attendance_slot(state)
	var reward := Quests.attendance_reward(state, data, slot)
	state.attendance = {"last_day": Quests.day_index(data, now), "count": int(state.attendance.get("count", 0)) + 1}
	_give(state, reward)
	return CommandResult.success([{"type": "attendance_claimed", "day": slot + 1, "reward": reward}])


static func _give(state: PlayerState, amount: int) -> void:
	state.cash += amount
	state.add_stat("quest_rewards", amount)


static func _feature_check(state: PlayerState, data: GameData, feature: String) -> CommandResult:
	if Progression.has_feature(state, data, feature):
		return CommandResult.success()
	var g := Progression.feature_grade(data, feature)
	return CommandResult.fail(ErrorCodes.FEATURE_LOCKED, {"grade": g, "grade_name": Progression.grade_info(data, g).get("name", "")})
