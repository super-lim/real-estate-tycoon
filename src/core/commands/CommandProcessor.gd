class_name CommandProcessor
extends RefCounted
## 게임 규칙의 단일 진입점. 모든 경제 행동은 커맨드(Dictionary)로 표현된다.
##   {"type": "buy_lot", "lot_id": "OLD-01"}
##   {"type": "start_construction", "lot_id": "OLD-01", "building_type": "small_shop"}
##   {"type": "start_upgrade", "lot_id": "OLD-01"}
##   {"type": "collect_rent", "lot_id": "OLD-01"}
##   {"type": "collect_all"}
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
	var max_jobs := int(data.economy.get("max_concurrent_jobs", 1))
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
	b.job_ends_at = now + int(def.build_time_sec)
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
	var max_jobs := int(data.economy.get("max_concurrent_jobs", 1))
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
	b.job_ends_at = now + UpgradeMath.time_sec(data, b.building_type, b.level)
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
	var amount := _take_buffer(state, state.get_lot(lot_id).building)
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
			total += _take_buffer(state, b)
			count += 1
	return CommandResult.success([{"type": "rent_collected_all", "amount": total, "count": count}])


static func _take_buffer(state: PlayerState, b: BuildingState) -> int:
	var amount := b.rent_buffer
	b.rent_buffer = 0
	state.cash += amount
	state.add_stat("rent_collected", amount)
	return amount
