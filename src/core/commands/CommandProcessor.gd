class_name CommandProcessor
extends RefCounted
## 게임 규칙의 단일 진입점. 모든 경제 행동은 커맨드(Dictionary)로 표현된다.
##   {"type": "buy_lot", "lot_id": "OLD-01"}
##   {"type": "start_construction", "lot_id": "OLD-01", "building_type": "small_shop"}
## validate → apply 순서. 검증 실패 시 상태를 전혀 바꾸지 않는다.
## 8단계에서 같은 규칙을 서버(RPC)에 구현하며, 이 파일과 테스트가 기준이 된다.


## 검증만 수행 (UI 버튼 비활성 사유 표시용). 성공이면 ok=true.
static func check(state: PlayerState, data: GameData, cmd: Dictionary, now: int) -> CommandResult:
	match str(cmd.get("type", "")):
		"buy_lot":
			return _validate_buy_lot(state, data, cmd)
		"start_construction":
			return _validate_start_construction(state, data, cmd)
	return CommandResult.fail(ErrorCodes.UNKNOWN_COMMAND)


static func execute(state: PlayerState, data: GameData, cmd: Dictionary, now: int) -> CommandResult:
	var v := check(state, data, cmd, now)
	if not v.ok:
		return v
	match str(cmd.type):
		"buy_lot":
			return _apply_buy_lot(state, data, cmd, now)
		"start_construction":
			return _apply_start_construction(state, data, cmd, now)
	return CommandResult.fail(ErrorCodes.UNKNOWN_COMMAND)


## 시간 경과 처리: 공사 완료, 회사 등급 상승. 발생한 이벤트 목록 반환.
static func tick(state: PlayerState, data: GameData, now: int) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var ids := state.lots.keys()
	ids.sort()
	for id in ids:
		var b: BuildingState = state.lots[id].building
		if b != null and b.status == BuildingState.STATUS_CONSTRUCTING and now >= b.job_ends_at:
			b.status = BuildingState.STATUS_OPERATING
			# 임대는 실제 준공 시각부터 발생 (오프라인 중 준공되어도 정확)
			b.rent_settled_at = b.job_ends_at
			state.add_stat("buildings_completed")
			events.append({"type": "construction_completed", "lot_id": id, "building_type": b.building_type, "at": b.job_ends_at})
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
	state.get_lot(lot_id).building = b
	state.cash -= cost
	state.add_stat("buildings_started")
	state.add_stat("total_spent", cost)
	return CommandResult.success([{"type": "construction_started", "lot_id": lot_id, "building_type": type_id, "ends_at": b.job_ends_at}])
