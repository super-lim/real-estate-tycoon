extends TestCase
## 4단계 경제 규칙: 임대 정산·상한·수령, 업그레이드, 오프라인 요약.
## 기준: OLD-02 (수요 1.00, 최대 Lv.8) + 소형 상가
##   L1 순임대 = 100×60×1.00×0.92 − 100×60×0.15 = 5,520 − 900 = 4,620 /h
##   L2 순임대 = 7,800×0.92 − 7,800×0.15 = 7,176 − 1,170 = 6,006 /h
##   버퍼 상한(8h) = 36,960

const T0 := 1_800_000_000
const TC := T0 + 30  # 소형 상가 준공 시각
var data: GameData
var s: PlayerState


func before_each() -> void:
	data = GameData.load_from_dir()
	s = _shop_state()


func _shop_state() -> PlayerState:
	var st := PlayerState.new_game(data, T0)
	CommandProcessor.execute(st, data, {"type": "buy_lot", "lot_id": "OLD-02"}, T0)
	CommandProcessor.execute(st, data, {"type": "start_construction", "lot_id": "OLD-02", "building_type": "small_shop"}, T0)
	return st


func _run(cmd: Dictionary, now: int) -> CommandResult:
	return CommandProcessor.execute(s, data, cmd, now)


func _shop() -> BuildingState:
	return s.get_lot("OLD-02").building


func test_rent_rates_match_balance_doc() -> void:
	var lot := data.get_lot("OLD-02")
	CommandProcessor.tick(s, data, TC)
	assert_eq(Settlement.rate_milli_per_hour(data, lot, _shop()), 4_620_000)
	assert_eq(Settlement.buffer_cap(data, lot, _shop()), 36_960)
	assert_near(RentMath.net_per_hour(data, lot, "small_shop", 2), 6006.0, 0.001)


func test_no_rent_during_construction() -> void:
	CommandProcessor.tick(s, data, TC - 1)
	assert_eq(_shop().rent_buffer, 0)
	CommandProcessor.tick(s, data, TC)
	assert_eq(_shop().rent_buffer, 0, "rent starts at completion time")
	assert_eq(_shop().rent_settled_at, TC)


func test_accrues_one_hour_exactly() -> void:
	CommandProcessor.tick(s, data, TC + 3600)
	assert_eq(_shop().rent_buffer, 4620)
	assert_eq(_shop().rent_carry_milli, 0)


func test_small_steps_equal_one_big_step() -> void:
	var other := _shop_state()
	for t in range(TC, TC + 2000, 7):
		CommandProcessor.tick(other, data, t)
	CommandProcessor.tick(other, data, TC + 2000)
	CommandProcessor.tick(s, data, TC + 2000)
	assert_eq(other.get_lot("OLD-02").building.rent_buffer, _shop().rent_buffer)
	assert_eq(other.get_lot("OLD-02").building.rent_carry_milli, _shop().rent_carry_milli)
	# 2000초 × 4,620/3600 = 2566.66… → 2566원 + 끝수 보관
	assert_eq(_shop().rent_buffer, 2566)


func test_buffer_is_capped_at_offline_hours() -> void:
	CommandProcessor.tick(s, data, TC + 100 * 3600)
	assert_eq(_shop().rent_buffer, 36_960)
	CommandProcessor.tick(s, data, TC + 200 * 3600)
	assert_eq(_shop().rent_buffer, 36_960, "stays at cap")
	# 아주 오랜 부재(10년)도 넘침 없이 상한
	CommandProcessor.tick(s, data, TC + 10 * 365 * 86400)
	assert_eq(_shop().rent_buffer, 36_960)


func test_collect_rent() -> void:
	var r := _run({"type": "collect_rent", "lot_id": "OLD-02"}, TC)
	assert_eq(r.error_code, ErrorCodes.NOTHING_TO_COLLECT)
	var cash := s.cash
	r = _run({"type": "collect_rent", "lot_id": "OLD-02"}, TC + 60)
	assert_true(r.ok, r.message())
	assert_eq(s.cash, cash + 77)  # 60초 × 4,620/3600 = 77
	assert_eq(_shop().rent_buffer, 0)
	assert_eq(int(s.stats.rent_collected), 77)
	var ev: Dictionary = r.events.filter(func(e): return e.type == "rent_collected")[0]
	assert_eq(int(ev.amount), 77)
	assert_eq(_run({"type": "collect_rent", "lot_id": "OLD-01"}, TC + 60).error_code, ErrorCodes.LOT_NOT_OWNED)


func test_collect_all() -> void:
	_run({"type": "buy_lot", "lot_id": "OLD-01"}, T0)
	_run({"type": "start_construction", "lot_id": "OLD-01", "building_type": "small_shop"}, T0)
	assert_eq(_run({"type": "collect_all"}, TC).error_code, ErrorCodes.NOTHING_TO_COLLECT)
	var cash := s.cash
	var r := _run({"type": "collect_all"}, TC + 3600)
	assert_true(r.ok, r.message())
	var ev: Dictionary = r.events.filter(func(e): return e.type == "rent_collected_all")[0]
	assert_eq(int(ev.count), 2)
	# OLD-01 수요 0.95: 6,000×0.95×0.92 − 900 = 4,344
	assert_eq(int(ev.amount), 4620 + 4344)
	assert_eq(s.cash, cash + 4620 + 4344)
	assert_eq(Settlement.total_buffer(s), 0)


func test_upgrade_cost_and_time_curve() -> void:
	assert_eq(UpgradeMath.cost(data, "small_shop", 1), 2100)
	assert_eq(UpgradeMath.time_sec(data, "small_shop", 1), 15)
	assert_eq(UpgradeMath.cost(data, "small_shop", 3), 4725)
	assert_eq(UpgradeMath.time_sec(data, "small_shop", 3), 29)
	assert_eq(UpgradeMath.cost(data, "small_shop", 9), 53821)  # 53,820.7 반올림
	assert_eq(UpgradeMath.time_sec(data, "small_shop", 9), 221)
	assert_eq(UpgradeMath.max_level(data, data.get_lot("OLD-02")), 8)
	assert_eq(UpgradeMath.max_level(data, data.get_lot("OLD-05")), 10)


func test_upgrade_flow_and_rent_during_upgrade() -> void:
	assert_eq(_run({"type": "start_upgrade", "lot_id": "OLD-02"}, TC - 1).error_code, ErrorCodes.BUILDING_BUSY)
	var cash := s.cash
	var r := _run({"type": "start_upgrade", "lot_id": "OLD-02"}, TC)
	assert_true(r.ok, r.message())
	assert_eq(s.cash, cash - 2100)
	assert_eq(_shop().status, BuildingState.STATUS_UPGRADING)
	assert_eq(_shop().job_ends_at, TC + 15)
	assert_eq(_shop().invested_total, 6000 + 2100)
	assert_eq(s.active_jobs(), 1)
	assert_eq(_run({"type": "start_upgrade", "lot_id": "OLD-02"}, TC + 1).error_code, ErrorCodes.BUILDING_BUSY)
	# 완료 전: 여전히 Lv.1, 임대는 계속
	CommandProcessor.tick(s, data, TC + 14)
	assert_eq(_shop().level, 1)
	assert_eq(_shop().rent_buffer, 17)  # 14초 × 4,620/3600 = 17.96
	# 완료 후 1시간: 15초는 Lv.1(19원), 3600초는 Lv.2(6,006원, 앞선 끝수 포함)
	var events := CommandProcessor.tick(s, data, TC + 15 + 3600)
	assert_eq(_shop().level, 2)
	assert_eq(_shop().status, BuildingState.STATUS_OPERATING)
	assert_eq(_shop().rent_buffer, 6025)
	assert_eq(events[0].type, "upgrade_completed")
	assert_eq(int(events[0].level), 2)
	assert_eq(int(s.stats.upgrades_completed), 1)


func test_upgrade_validation() -> void:
	assert_eq(_run({"type": "start_upgrade", "lot_id": "OLD-01"}, TC).error_code, ErrorCodes.LOT_NOT_OWNED)
	_run({"type": "buy_lot", "lot_id": "OLD-01"}, TC)
	assert_eq(_run({"type": "start_upgrade", "lot_id": "OLD-01"}, TC).error_code, ErrorCodes.NO_BUILDING)
	_shop().level = 8
	CommandProcessor.tick(s, data, TC)
	var r := _run({"type": "start_upgrade", "lot_id": "OLD-02"}, TC)
	assert_eq(r.error_code, ErrorCodes.MAX_LEVEL)
	assert_eq(r.message(), "최고 레벨입니다 (Lv.8)")
	_shop().level = 1
	s.cash = 100
	r = _run({"type": "start_upgrade", "lot_id": "OLD-02"}, TC)
	assert_eq(r.error_code, ErrorCodes.NOT_ENOUGH_CASH)
	assert_eq(int(r.params.short), 2000)


func test_upgrade_completes_while_offline() -> void:
	_run({"type": "start_upgrade", "lot_id": "OLD-02"}, TC)
	CommandProcessor.tick(s, data, TC + 20 * 3600)
	assert_eq(_shop().level, 2)
	# 상한은 새 레벨 기준: 6,006 × 8
	assert_eq(_shop().rent_buffer, 48_048)


func test_total_assets_include_uncollected_rent() -> void:
	CommandProcessor.tick(s, data, TC)
	var before := Progression.total_assets(s, data)
	CommandProcessor.tick(s, data, TC + 3600)
	assert_eq(Progression.total_assets(s, data), before + 4620)


func test_failed_command_keeps_time_progress_events() -> void:
	# 실패한 커맨드라도 그 사이 준공은 반영·보고된다
	var r := _run({"type": "buy_lot", "lot_id": "OLD-10"}, TC + 5)
	assert_false(r.ok)
	assert_false(_shop().is_busy())
	assert_eq(r.events[0].type, "construction_completed")


func test_save_roundtrip_with_upgrade_and_rent() -> void:
	_run({"type": "start_upgrade", "lot_id": "OLD-02"}, TC + 100)
	CommandProcessor.tick(s, data, TC + 105)
	var r := SaveCodec.decode(SaveCodec.encode(s, TC + 105))
	assert_true(r.ok)
	var b: BuildingState = r.state.get_lot("OLD-02").building
	assert_eq(b.status, BuildingState.STATUS_UPGRADING)
	assert_eq(b.rent_buffer, _shop().rent_buffer)
	assert_eq(b.rent_carry_milli, _shop().rent_carry_milli)


func test_offline_report() -> void:
	assert_empty(OfflineReport.build(s, data, [], 30, 500), "short absence → no report")
	assert_empty(OfflineReport.build(s, data, [], 3600, 0), "nothing happened → no report")
	var events := CommandProcessor.tick(s, data, TC + 9 * 3600)
	var rep := OfflineReport.build(s, data, events, 9 * 3600, Settlement.total_buffer(s))
	assert_eq(int(rep.completed), 1)
	assert_eq(int(rep.rent_gained), 36_960)
	assert_eq(int(rep.collectable), 36_960)
	assert_eq(int(rep.capped), 1)
