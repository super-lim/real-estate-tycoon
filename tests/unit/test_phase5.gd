extends TestCase
## 5단계 규칙: 매각, 재건축, 등급 혜택, 튜토리얼 퀘스트, 일일 미션, 출석.

const T0 := 1_800_000_000  # 한국 시간 기준 하루 중 약 17시 (초기화까지 약 7.2시간)
const TC := T0 + 30
var data: GameData
var s: PlayerState


func before_each() -> void:
	data = GameData.load_from_dir()
	s = PlayerState.new_game(data, T0)
	_run({"type": "buy_lot", "lot_id": "OLD-02"}, T0)
	_run({"type": "start_construction", "lot_id": "OLD-02", "building_type": "small_shop"}, T0)


func _run(cmd: Dictionary, now: int) -> CommandResult:
	return CommandProcessor.execute(s, data, cmd, now)


func _ev(r: CommandResult, type: String) -> Dictionary:
	for e in r.events:
		if e.type == type:
			return e
	return {}


# --- 등급 혜택 ---

func test_grade_perks_accumulate() -> void:
	assert_eq(Progression.max_jobs(s, data), 2)
	assert_near(Progression.time_mult(s, data), 1.0)
	assert_false(Progression.has_feature(s, data, "sell"))
	s.company_grade = 2
	assert_true(Progression.has_feature(s, data, "sell"))
	assert_true(Progression.has_feature(s, data, "rebuild"))
	s.company_grade = 4
	assert_eq(Progression.max_jobs(s, data), 3)
	assert_near(Progression.time_mult(s, data), 0.9)
	assert_eq(Progression.build_time(s, data, "office"), 3240)
	s.company_grade = 6
	assert_eq(Progression.max_jobs(s, data), 4)
	assert_near(Progression.time_mult(s, data), 0.765)


func test_construction_uses_grade_time() -> void:
	s.company_grade = 4
	_run({"type": "buy_lot", "lot_id": "OLD-01"}, T0)
	_run({"type": "start_construction", "lot_id": "OLD-01", "building_type": "multi_family"}, T0)
	assert_eq(s.get_lot("OLD-01").building.job_ends_at, T0 + 108)  # 120 × 0.9


func test_next_grade_progress() -> void:
	s.cash = 125_000 - Progression.total_assets(s, data) + s.cash
	assert_near(Progression.next_grade_progress(s, data), 0.5, 0.001)


# --- 매각 ---

func test_sell_requires_grade_2() -> void:
	var r := _run({"type": "sell_lot", "lot_id": "OLD-02"}, TC)
	assert_eq(r.error_code, ErrorCodes.FEATURE_LOCKED)
	assert_eq(r.message(), "회사 등급 2(소형 개발사)부터 가능합니다")


func test_sell_lot_price_and_state() -> void:
	s.company_grade = 2
	assert_eq(_run({"type": "sell_lot", "lot_id": "OLD-02"}, TC - 1).error_code, ErrorCodes.BUILDING_BUSY)
	var cash := s.cash
	var r := _run({"type": "sell_lot", "lot_id": "OLD-02"}, TC + 3600)
	assert_true(r.ok, r.message())
	# (토지 3,900 + 건물 6,000×0.9) × 0.97 = 9,021 + 미수령 4,620 자동 수령
	var e := _ev(r, "lot_sold")
	assert_eq(int(e.price), 9021)
	assert_eq(int(e.rent), 4620)
	assert_eq(s.cash, cash + 9021 + 4620)
	assert_false(s.owns("OLD-02"))
	assert_eq(int(s.stats.lots_sold), 1)
	# 다시 살 수 있다 (판매가 그대로)
	assert_true(_run({"type": "buy_lot", "lot_id": "OLD-02"}, TC + 3600).ok)


func test_selling_never_increases_total_assets() -> void:
	s.company_grade = 2
	CommandProcessor.tick(s, data, TC + 100)
	var before := Progression.total_assets(s, data)
	_run({"type": "sell_lot", "lot_id": "OLD-02"}, TC + 100)
	assert_true(Progression.total_assets(s, data) < before, "fee makes selling a small loss")
	assert_eq(s.company_grade, 2, "grade never drops")


# --- 재건축 ---

func test_rebuild_validation() -> void:
	CommandProcessor.tick(s, data, TC)
	assert_eq(_run({"type": "rebuild", "lot_id": "OLD-02", "building_type": "multi_family"}, TC).error_code, ErrorCodes.FEATURE_LOCKED)
	s.company_grade = 2
	assert_eq(_run({"type": "rebuild", "lot_id": "OLD-02", "building_type": "small_shop"}, TC).error_code, ErrorCodes.SAME_BUILDING)
	assert_eq(_run({"type": "rebuild", "lot_id": "OLD-02", "building_type": "office"}, TC).error_code, ErrorCodes.BUILDING_NOT_ALLOWED)
	_run({"type": "buy_lot", "lot_id": "OLD-01"}, TC)
	assert_eq(_run({"type": "rebuild", "lot_id": "OLD-01", "building_type": "small_shop"}, TC).error_code, ErrorCodes.NO_BUILDING)


func test_rebuild_replaces_building() -> void:
	s.company_grade = 2
	_run({"type": "start_upgrade", "lot_id": "OLD-02"}, TC)
	CommandProcessor.tick(s, data, TC + 3600)  # Lv.2, 투자 8,100
	var cash := s.cash
	var buf := s.get_lot("OLD-02").building.rent_buffer
	assert_eq(CommandProcessor.rebuild_cost(s, data, "OLD-02", "multi_family"), 810 + 16000)
	var r := _run({"type": "rebuild", "lot_id": "OLD-02", "building_type": "multi_family"}, TC + 3600)
	assert_true(r.ok, r.message())
	var b := s.get_lot("OLD-02").building
	assert_eq(b.building_type, "multi_family")
	assert_eq(b.level, 1)
	assert_true(b.is_constructing())
	assert_eq(b.invested_total, 16000, "old investment is written off")
	assert_eq(s.cash, cash + buf - 810 - 16000)
	assert_eq(_ev(r, "building_rebuilt").old_type, "small_shop")
	assert_eq(int(s.stats.buildings_rebuilt), 1)
	assert_eq(s.get_lot("OLD-02").rent_collected_total, buf, "lot keeps its rent history")


# --- 튜토리얼 ---

func test_tutorial_chain() -> void:
	# T01(매입) 은 before_each 에서 달성
	var q := Quests.current_tutorial(s, data)
	assert_eq(q.id, "T01")
	assert_eq(_run({"type": "claim_quest", "quest_id": "T02"}, T0).error_code, ErrorCodes.QUEST_NOT_ACTIVE)
	var cash := s.cash
	var r := _run({"type": "claim_quest", "quest_id": "T01"}, T0)
	assert_true(r.ok, r.message())
	assert_eq(s.cash, cash + 2000)
	assert_eq(_run({"type": "claim_quest", "quest_id": "T01"}, T0).error_code, ErrorCodes.QUEST_NOT_ACTIVE, "no double claim")
	assert_true(_run({"type": "claim_quest", "quest_id": "T02"}, T0).ok)
	# T03 준공 전에는 받을 수 없음
	assert_eq(_run({"type": "claim_quest", "quest_id": "T03"}, T0 + 10).error_code, ErrorCodes.QUEST_NOT_DONE)
	assert_eq(Quests.progress(s, data, Quests.current_tutorial(s, data).condition), [0, 1])
	assert_true(_run({"type": "claim_quest", "quest_id": "T03"}, TC).ok)
	assert_eq(s.tutorial_index, 3)
	assert_eq(int(s.stats.quest_rewards), 7000)


func test_tutorial_conditions() -> void:
	assert_true(Quests.is_met(s, data, {"stat": "lots_bought", "min": 1}))
	assert_false(Quests.is_met(s, data, {"building_type": "officetel"}))
	assert_true(Quests.is_met(s, data, {"building_type_any": ["office", "small_shop"]}))
	assert_eq(Quests.progress(s, data, {"lots_owned": 10}), [1, 10])
	assert_eq(Quests.progress(s, data, {"max_level": 3}), [1, 3])


# --- 일일 미션 ---

func test_daily_missions_generated_deterministically() -> void:
	CommandProcessor.tick(s, data, TC)
	assert_eq((s.daily.missions as Array).size(), 3)
	var a := Quests.generate_daily(PlayerState.from_dict(s.to_dict()), data, int(s.daily.day) + 1)
	var b := Quests.generate_daily(PlayerState.from_dict(s.to_dict()), data, int(s.daily.day) + 1)
	assert_eq(JSON.stringify(a), JSON.stringify(b), "same day + same player state → same missions")
	var ids := {}
	for m in s.daily.missions:
		ids[m.id] = true
		assert_true(int(m.reward) >= 2000)
	assert_eq(ids.size(), 3, "no duplicate missions")


func test_daily_resets_at_kst_midnight() -> void:
	CommandProcessor.tick(s, data, TC)
	var day := int(s.daily.day)
	var to_reset := Quests.seconds_to_reset(data, TC)
	assert_true(to_reset > 0 and to_reset <= 86400)
	var events := CommandProcessor.tick(s, data, TC + to_reset - 1)
	assert_eq(int(s.daily.day), day)
	events = CommandProcessor.tick(s, data, TC + to_reset)
	assert_eq(int(s.daily.day), day + 1)
	assert_true(events.any(func(e): return e.type == "daily_refreshed"))
	# 자정 = UTC 15시
	assert_eq(posmod(TC + to_reset, 86400), 15 * 3600)


func test_daily_progress_and_claim() -> void:
	CommandProcessor.tick(s, data, TC)
	var missions: Array = s.daily.missions
	var idx := -1
	for i in missions.size():
		if missions[i].stat == "collect_actions":
			idx = i
	if idx < 0:
		# 이 날짜에 수령 미션이 없으면 직접 넣어 규칙만 검증
		s.daily.missions[0] = {"id": "D_COLLECT", "title": "t", "stat": "collect_actions", "target": 2, "reward": 3000}
		s.daily.baseline["collect_actions"] = int(s.stats.get("collect_actions", 0))
		idx = 0
	var target := int(s.daily.missions[idx].target)
	assert_eq(_run({"type": "claim_daily", "index": idx}, TC).error_code, ErrorCodes.QUEST_NOT_DONE)
	for k in target:
		_run({"type": "collect_all"}, TC + 60 * (k + 1))
	assert_true(Quests.mission_done(s, idx))
	var cash := s.cash
	var r := _run({"type": "claim_daily", "index": idx}, TC + 60 * target)
	assert_true(r.ok, r.message())
	assert_eq(s.cash, cash + int(s.daily.missions[idx].reward))
	assert_eq(_run({"type": "claim_daily", "index": idx}, TC + 60 * target).error_code, ErrorCodes.ALREADY_CLAIMED)
	assert_eq(_run({"type": "claim_daily_bonus"}, TC + 60 * target).error_code, ErrorCodes.QUEST_NOT_DONE)


func test_daily_bonus_after_all_claimed() -> void:
	CommandProcessor.tick(s, data, TC)
	for i in (s.daily.missions as Array).size():
		s.daily.claimed[i] = true
	var cash := s.cash
	assert_true(_run({"type": "claim_daily_bonus"}, TC).ok)
	assert_eq(s.cash, cash + int(s.daily.bonus_reward))
	assert_eq(_run({"type": "claim_daily_bonus"}, TC).error_code, ErrorCodes.ALREADY_CLAIMED)


func test_daily_survives_save() -> void:
	CommandProcessor.tick(s, data, TC)
	s.daily.claimed[1] = true
	var r := SaveCodec.decode(SaveCodec.encode(s, TC))
	var s2: PlayerState = r.state
	assert_eq(JSON.stringify(s2.daily), JSON.stringify(s.daily))
	assert_eq(typeof(s2.daily.day), TYPE_INT)
	assert_eq(typeof(s2.daily.missions[0].target), TYPE_INT)
	# 불러온 뒤 같은 날 tick 해도 미션이 바뀌지 않음
	CommandProcessor.tick(s2, data, TC + 10)
	assert_true(bool(s2.daily.claimed[1]))


# --- 출석 ---

func test_attendance_once_per_day_and_cycle() -> void:
	var r := _run({"type": "claim_attendance"}, TC)
	assert_true(r.ok, r.message())
	assert_eq(int(_ev(r, "attendance_claimed").day), 1)
	assert_eq(_run({"type": "claim_attendance"}, TC + 60).error_code, ErrorCodes.ALREADY_CLAIMED)
	# 하루를 건너뛰어도 다음 칸
	r = _run({"type": "claim_attendance"}, TC + 3 * 86400)
	assert_eq(int(_ev(r, "attendance_claimed").day), 2)
	for k in 5:
		_run({"type": "claim_attendance"}, TC + (4 + k) * 86400)
	assert_eq(Quests.attendance_slot(s), 0, "7 claims → cycle restarts")


func test_claimable_count() -> void:
	CommandProcessor.tick(s, data, TC)
	# 튜토리얼 T01 + 출석 + (미션 생성 이후 행동으로 이미 달성한 미션)
	var done := 0
	for i in (s.daily.missions as Array).size():
		if Quests.mission_done(s, i):
			done += 1
	assert_eq(Quests.claimable_count(s, data, TC), 2 + done)
	_run({"type": "claim_attendance"}, TC)
	assert_eq(Quests.claimable_count(s, data, TC), 1 + done)
