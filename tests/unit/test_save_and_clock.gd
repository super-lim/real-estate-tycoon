extends TestCase

var data: GameData


func before_each() -> void:
	data = GameData.load_from_dir()


func test_save_roundtrip() -> void:
	var s := PlayerState.new_game(data, 1000)
	CommandProcessor.execute(s, data, {"type": "buy_lot", "lot_id": "OLD-02"}, 1000)
	CommandProcessor.execute(s, data, {"type": "start_construction", "lot_id": "OLD-02", "building_type": "small_shop"}, 1001)
	s.company_grade = 2
	var text := SaveCodec.encode(s, 1002)
	var r := SaveCodec.decode(text)
	assert_true(r.ok, str(r.get("error")))
	var s2: PlayerState = r.state
	assert_eq(r.saved_at, 1002)
	assert_eq(JSON.stringify(s2.to_dict()), JSON.stringify(s.to_dict()))
	assert_eq(s2.get_lot("OLD-02").building.job_ends_at, 1031)


func test_decode_rejects_bad_data() -> void:
	assert_eq(SaveCodec.decode("{not json").error, "corrupted")
	assert_eq(SaveCodec.decode("[1,2]").error, "corrupted")
	assert_eq(SaveCodec.decode('{"version": 99, "cash": 1}').error, "newer_version")
	assert_eq(SaveCodec.decode('{"cash": 1}').error, "invalid_version")
	assert_eq(SaveCodec.decode('{"version": 1, "cash": -5}').error, "invalid_values")


func test_clock_is_monotonic_and_detects_rollback() -> void:
	var fake := {"t": 1000.0}
	var clock := TrustedClock.new(func() -> float: return fake.t)
	assert_eq(clock.now(), 1000)
	fake.t = 1500.4
	assert_eq(clock.now(), 1500)
	fake.t = 1498.0  # 허용 오차 안의 역행 — 고정, 감지 안 함
	assert_eq(clock.now(), 1500)
	assert_false(clock.rollback_detected)
	fake.t = 900.0  # 시간 조작
	assert_eq(clock.now(), 1500)
	assert_true(clock.rollback_detected)


func test_clock_offset() -> void:
	var clock := TrustedClock.new(func() -> float: return 100.0)
	clock.offset = 50
	assert_eq(clock.now(), 150)


func test_rollback_reported_once_per_incident() -> void:
	var fake := {"t": 1000.0}
	var clock := TrustedClock.new(func() -> float: return fake.t)
	clock.now()
	fake.t = 500.0
	clock.now()
	assert_true(clock.rollback_detected)
	clock.rollback_detected = false  # 소비자가 알림 처리
	clock.now()
	clock.now()
	assert_false(clock.rollback_detected, "no repeat while still behind")
	fake.t = 1001.0  # 시계가 따라잡음
	clock.now()
	fake.t = 10.0  # 새 역행
	clock.now()
	assert_true(clock.rollback_detected, "new incident reported")


func test_reset_clears_future_trusted_time() -> void:
	var clock := TrustedClock.new(func() -> float: return 1000.0)
	clock.offset = 5000
	clock.now()
	clock.reset(true)
	assert_eq(clock.now(), 1000)
	assert_false(clock.rollback_detected)
