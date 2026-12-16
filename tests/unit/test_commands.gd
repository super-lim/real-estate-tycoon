extends TestCase

const T0 := 1_800_000_000
var data: GameData
var s: PlayerState


func before_each() -> void:
	data = GameData.load_from_dir()
	s = PlayerState.new_game(data, T0)


func _run(cmd: Dictionary, now: int = T0) -> CommandResult:
	return CommandProcessor.execute(s, data, cmd, now)


func test_new_game_uses_starting_cash() -> void:
	assert_eq(s.cash, 30000)
	assert_eq(s.company_grade, 1)
	assert_eq(s.lots.size(), 0)


func test_buy_lot_success() -> void:
	var r := _run({"type": "buy_lot", "lot_id": "OLD-02"})
	assert_true(r.ok, r.message())
	assert_eq(s.cash, 30000 - 3900)
	assert_true(s.owns("OLD-02"))
	assert_eq(s.get_lot("OLD-02").purchase_price, 3900)
	assert_eq(r.events[0].type, "lot_purchased")


func test_buy_lot_failures_do_not_change_state() -> void:
	assert_eq(_run({"type": "buy_lot", "lot_id": "NOPE"}).error_code, ErrorCodes.UNKNOWN_LOT)
	var r := _run({"type": "buy_lot", "lot_id": "OLD-10"})  # 70,000 > 30,000
	assert_eq(r.error_code, ErrorCodes.NOT_ENOUGH_CASH)
	assert_eq(int(r.params.short), 40000)
	assert_eq(r.message(), "현금이 ₩40,000 부족합니다")
	assert_eq(s.cash, 30000)
	_run({"type": "buy_lot", "lot_id": "OLD-01"})
	assert_eq(_run({"type": "buy_lot", "lot_id": "OLD-01"}).error_code, ErrorCodes.LOT_ALREADY_OWNED)
	assert_eq(s.cash, 30000 - 3600)


func test_start_construction_success() -> void:
	_run({"type": "buy_lot", "lot_id": "OLD-02"})
	var r := _run({"type": "start_construction", "lot_id": "OLD-02", "building_type": "small_shop"}, T0 + 10)
	assert_true(r.ok, r.message())
	var b := s.get_lot("OLD-02").building
	assert_eq(b.status, BuildingState.STATUS_CONSTRUCTING)
	assert_eq(b.job_started_at, T0 + 10)
	assert_eq(b.job_ends_at, T0 + 10 + 30)
	assert_eq(b.invested_total, 6000)
	assert_eq(s.cash, 30000 - 3900 - 6000)
	assert_eq(s.active_jobs(), 1)


func test_start_construction_validation() -> void:
	var c := {"type": "start_construction", "lot_id": "OLD-02", "building_type": "small_shop"}
	assert_eq(_run(c).error_code, ErrorCodes.LOT_NOT_OWNED)
	_run({"type": "buy_lot", "lot_id": "OLD-02"})
	assert_eq(_run({"type": "start_construction", "lot_id": "OLD-02", "building_type": "officetel"}).error_code, ErrorCodes.BUILDING_NOT_ALLOWED)
	assert_eq(_run({"type": "start_construction", "lot_id": "OLD-02", "building_type": "castle"}).error_code, ErrorCodes.UNKNOWN_BUILDING)
	assert_true(_run(c).ok)
	assert_eq(_run(c).error_code, ErrorCodes.LOT_NOT_EMPTY)


func test_locked_building_requires_grade() -> void:
	s.cash = 200000
	_run({"type": "buy_lot", "lot_id": "OLD-08"})
	var r := _run({"type": "start_construction", "lot_id": "OLD-08", "building_type": "apartment"})
	assert_eq(r.error_code, ErrorCodes.GRADE_REQUIRED)
	assert_eq(r.message(), "회사 등급 2(소형 개발사) 필요")


func test_officetel_requires_total_assets() -> void:
	s.cash = 60000
	_run({"type": "buy_lot", "lot_id": "OLD-05"})  # 자산 60,000 < 100,000
	var r := _run({"type": "start_construction", "lot_id": "OLD-05", "building_type": "officetel"})
	assert_eq(r.error_code, ErrorCodes.ASSETS_REQUIRED)
	s.cash = 120000
	assert_true(_run({"type": "start_construction", "lot_id": "OLD-05", "building_type": "officetel"}).ok)


func test_job_slot_limit() -> void:
	s.cash = 100000
	for id in ["OLD-01", "OLD-02", "OLD-03"]:
		_run({"type": "buy_lot", "lot_id": id})
	assert_true(_run({"type": "start_construction", "lot_id": "OLD-01", "building_type": "small_shop"}).ok)
	assert_true(_run({"type": "start_construction", "lot_id": "OLD-02", "building_type": "small_shop"}).ok)
	var r := _run({"type": "start_construction", "lot_id": "OLD-03", "building_type": "small_shop"})
	assert_eq(r.error_code, ErrorCodes.JOB_SLOTS_FULL)
	CommandProcessor.tick(s, data, T0 + 30)
	assert_true(_run({"type": "start_construction", "lot_id": "OLD-03", "building_type": "small_shop"}, T0 + 30).ok)


func test_tick_completes_construction_at_end_time() -> void:
	_run({"type": "buy_lot", "lot_id": "OLD-02"})
	_run({"type": "start_construction", "lot_id": "OLD-02", "building_type": "multi_family"})
	assert_eq(CommandProcessor.tick(s, data, T0 + 119).size(), 0)
	assert_eq(s.get_lot("OLD-02").building.status, BuildingState.STATUS_CONSTRUCTING)
	# 오프라인 1시간 후 접속해도 임대 기준 시각은 실제 준공 시각
	var events := CommandProcessor.tick(s, data, T0 + 3600)
	assert_eq(events.size(), 1)
	assert_eq(events[0].type, "construction_completed")
	var b := s.get_lot("OLD-02").building
	assert_eq(b.status, BuildingState.STATUS_OPERATING)
	assert_eq(b.rent_settled_at, T0 + 3600)
	# 임대는 준공(T0+120)부터: 다가구 8,316/h × 3,480초 = 8,038.8 → 8,038
	assert_eq(b.rent_buffer, 8038)
	assert_eq(int(s.stats.buildings_completed), 1)


func test_grade_up_on_total_assets() -> void:
	s.cash = 260000
	var events := CommandProcessor.tick(s, data, T0)
	assert_eq(s.company_grade, 2)
	assert_eq(events[0].type, "grade_up")
	s.cash = 0
	CommandProcessor.tick(s, data, T0)
	assert_eq(s.company_grade, 2, "grade never decreases")


func test_total_assets() -> void:
	_run({"type": "buy_lot", "lot_id": "OLD-02"})
	_run({"type": "start_construction", "lot_id": "OLD-02", "building_type": "small_shop"})
	# 현금 20,100 + 토지 3,900 + 건물 6,000×0.9
	assert_eq(Progression.total_assets(s, data), 20100 + 3900 + 5400)
