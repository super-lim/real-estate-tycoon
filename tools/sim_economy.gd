extends SceneTree
## 경제 시뮬레이터: 가상 플레이어가 실제 게임 규칙(CommandProcessor)으로 N시간 플레이한다.
## 밸런스 수치(data/balance/*.json)를 바꾼 뒤 성장 곡선이 의도대로인지 확인하는 용도.
##
## 실행: godot --headless --path . -s tools/sim_economy.gd -- [--profile=all|active|casual|idle] [--hours=168] [--out=build/sim]
##       [--set=upgrade_cost_growth=1.8,rent_time_scale=30]   economy.json 값을 이번 실행에서만 바꿔 비교 (파일은 그대로)
## 출력: 프로필별 CSV (시간별 자산 곡선) + 콘솔 요약 (마일스톤 도달 시각, 화폐 유입/유출)
##
## 가상 플레이어 전략 (탐욕적):
##   접속할 때마다 임대료 일괄 수령 → "시간당 순수익 증가 ÷ 비용"이 가장 높은 행동부터 실행
##   (매입+건설 / 빈 필지 건설 / 업그레이드). 가장 좋은 행동을 살 돈이 없으면 모은다.
## 주의: autoload 를 쓰지 않는다 (-s 스크립트는 autoload 등록 전에 컴파일됨). core 클래스만 사용.

const START := 1_900_000_000
const HOUR := 3600

## 접속 패턴. 시작 시각 = 오전 9시로 가정.
const PROFILES := {
	"active": "첫 1시간 2분마다, 이후 깨어 있는 16시간 동안 30분마다 접속",
	"casual": "첫 15분 1분마다, 이후 하루 4번(9시·12시 반·19시·23시) 접속",
	"idle": "첫 10분 1분마다, 이후 하루 2번(9시·21시) 접속",
}

var data: GameData


func _initialize() -> void:
	var args := {"profile": "all", "hours": "168", "out": "build/sim"}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var p := a.substr(2).split("=", true, 1)
			args[p[0]] = p[1]
	data = GameData.load_from_dir()
	if args.has("set"):
		for kv in str(args.set).split(","):
			var p := kv.split("=")
			data.economy[p[0]] = float(p[1])
			print("override: %s = %s" % [p[0], p[1]])
	var errors := data.validate()
	if not errors.is_empty():
		printerr("data invalid: ", errors)
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + args.out))
	var names: Array = PROFILES.keys() if args.profile == "all" else [args.profile]
	print("경제 시뮬레이션 — %d시간, rent_time_scale=%s, offline_cap=%sh" % [int(args.hours), data.economy.rent_time_scale, data.economy.offline_cap_hours])
	for n in names:
		var result := simulate(str(n), int(args.hours) * HOUR)
		var path := "res://%s/economy_%s.csv" % [args.out, n]
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(result.csv)
		f.close()
		print_summary(str(n), result)
		print("  CSV: %s" % ProjectSettings.globalize_path(path))
	quit(0)


func checkins(profile: String, duration: int) -> Array[int]:
	var times: Array[int] = []
	var first_len: int = {"active": HOUR, "casual": 15 * 60, "idle": 10 * 60}[profile]
	var first_step: int = {"active": 120, "casual": 60, "idle": 60}[profile]
	for t in range(0, first_len + 1, first_step):
		times.append(t)
	var day := 0
	while day * 24 * HOUR < duration:
		var slots: Array = []
		match profile:
			"active":
				for half in range(0, 32):  # 9시 ~ 다음날 1시, 30분 간격
					slots.append(half * 1800)
			"casual":
				slots = [0, int(3.5 * HOUR), 10 * HOUR, 14 * HOUR]
			"idle":
				slots = [0, 12 * HOUR]
		for s in slots:
			var t: int = day * 24 * HOUR + int(s)
			if t > first_len and t <= duration:
				times.append(t)
		day += 1
	times.sort()
	return times


func simulate(profile: String, duration: int) -> Dictionary:
	var s := PlayerState.new_game(data, START)
	var milestones := {}
	var csv := PackedStringArray(["hour,cash,total_assets,net_per_hour,grade,lots,buildings,level_sum,rent_collected,spent,rent_lost_to_cap"])
	var next_sample := 0
	var lost := 0
	var no_goal := 0
	var visits := 0
	for t in checkins(profile, duration):
		var now := START + t
		# 샘플링: 접속 사이 시간대도 자산 곡선이 보이도록 1시간 단위 기록
		while next_sample <= t:
			_sample(s, START + next_sample, csv, lost)
			next_sample += HOUR
		lost += _lost_to_cap(s, now)
		CommandProcessor.tick(s, data, now)
		_mark(milestones, "first_collect", t, int(s.stats.get("rent_collected", 0)) > 0)
		var r := CommandProcessor.execute(s, data, {"type": "collect_all"}, now)
		if r.ok:
			_mark(milestones, "first_collect", t, true)
		_claim_rewards(s, now)
		_play(s, now, t, milestones)
		_claim_rewards(s, now)
		_mark(milestones, "assets_100k", t, Progression.total_assets(s, data) >= 100_000)
		_mark(milestones, "grade_2", t, s.company_grade >= 2)
		_mark(milestones, "grade_3", t, s.company_grade >= 3)
		_mark(milestones, "grade_4", t, s.company_grade >= 4)
		_mark(milestones, "all_lots_owned", t, s.lots.size() == data.lots.size())
		_mark(milestones, "all_max_level", t, _all_maxed(s))
		visits += 1
		if not _has_goal(s):
			no_goal += 1
			_mark(milestones, "first_no_goal", t, true)
	_sample(s, START + duration, csv, lost)
	return {"state": s, "milestones": milestones, "csv": "\n".join(csv) + "\n", "lost": lost, "duration": duration, "no_goal": no_goal, "visits": visits}


## 접속을 마친 시점에 "다음 목표"가 남아 있는가: 튜토리얼 진행 중 / 오늘 미션 미완료 / 아직 키울 건물이 있음
func _has_goal(s: PlayerState) -> bool:
	if not Quests.current_tutorial(s, data).is_empty():
		return true
	if not bool(s.daily.get("bonus_claimed", false)):
		return true
	return not _all_maxed(s)


## 접속 중 행동: 가장 효율 좋은 행동을 살 수 있는 동안 반복
func _play(s: PlayerState, now: int, t: int, milestones: Dictionary) -> void:
	for _i in 50:
		var best := _best_action(s, now)
		if best.is_empty() or s.cash < int(best.cost):
			return
		var ok := true
		for cmd in best.cmds:
			var r := CommandProcessor.execute(s, data, cmd, now)
			if not r.ok:
				ok = false
				break
			if cmd.type == "start_upgrade":
				_mark(milestones, "first_upgrade", t, true)
			if cmd.type == "start_construction" or cmd.type == "rebuild":
				_mark(milestones, "first_" + str(cmd.building_type), t, true)
			if cmd.type == "rebuild":
				_mark(milestones, "first_rebuild", t, true)
		if not ok:
			return


func _best_action(s: PlayerState, now: int) -> Dictionary:
	var max_jobs := Progression.max_jobs(s, data)
	if s.active_jobs() >= max_jobs:
		return {}
	var best := {}
	for lot in data.lots:
		var id := str(lot.id)
		var ls := s.get_lot(id)
		if ls == null or ls.building == null:
			var land := 0 if ls != null else int(lot.price)
			for type_id in lot.allowed_types:
				if not Progression.unlock_status(s, data, str(type_id)).unlocked:
					continue
				var cost := land + int(data.get_building(str(type_id)).construction_cost)
				var gain := RentMath.net_per_hour(data, lot, str(type_id), 1)
				var cmds: Array = []
				if ls == null:
					cmds.append({"type": "buy_lot", "lot_id": id})
				cmds.append({"type": "start_construction", "lot_id": id, "building_type": type_id})
				best = _better(best, {"score": gain / cost, "cost": cost, "cmds": cmds})
		elif not ls.building.is_busy() and ls.building.level < UpgradeMath.max_level(data, lot):
			var b := ls.building
			var cost := UpgradeMath.cost(data, b.building_type, b.level)
			var gain := UpgradeMath.net_gain_per_hour(data, lot, b.building_type, b.level)
			best = _better(best, {"score": gain / cost, "cost": cost, "cmds": [{"type": "start_upgrade", "lot_id": id}]})
		if ls != null and ls.building != null and not ls.building.is_busy() and Progression.has_feature(s, data, "rebuild"):
			# 재건축: 지금 건물(현재 레벨) 대비 새 건물 Lv.1 순임대가 늘어나는 경우만
			var b := ls.building
			var cur := RentMath.net_per_hour(data, lot, b.building_type, b.level)
			for type_id in lot.allowed_types:
				if str(type_id) == b.building_type or not Progression.unlock_status(s, data, str(type_id)).unlocked:
					continue
				var gain := RentMath.net_per_hour(data, lot, str(type_id), 1) - cur
				if gain <= 0.0:
					continue
				var cost := CommandProcessor.rebuild_cost(s, data, id, str(type_id))
				best = _better(best, {"score": gain / cost, "cost": cost, "cmds": [{"type": "rebuild", "lot_id": id, "building_type": type_id}]})
	return best


## 받을 수 있는 보상을 모두 받는다: 출석, 튜토리얼(연속), 일일 미션, 올클리어 보너스
func _claim_rewards(s: PlayerState, now: int) -> void:
	CommandProcessor.execute(s, data, {"type": "claim_attendance"}, now)
	for _i in 20:
		var q := Quests.current_tutorial(s, data)
		if q.is_empty() or not CommandProcessor.execute(s, data, {"type": "claim_quest", "quest_id": str(q.id)}, now).ok:
			break
	for i in (s.daily.get("missions", []) as Array).size():
		CommandProcessor.execute(s, data, {"type": "claim_daily", "index": i}, now)
	CommandProcessor.execute(s, data, {"type": "claim_daily_bonus"}, now)


static func _better(a: Dictionary, b: Dictionary) -> Dictionary:
	return b if a.is_empty() or float(b.score) > float(a.score) else a


## 이번 접속 전까지 보관 한도 때문에 사라진 임대료 추정
func _lost_to_cap(s: PlayerState, now: int) -> int:
	var lost := 0
	for id in s.lots:
		var b: BuildingState = s.lots[id].building
		if b == null:
			continue
		var copy := BuildingState.from_dict(b.to_dict())
		if copy.is_constructing():
			if copy.job_ends_at >= now:
				continue
			copy.status = BuildingState.STATUS_OPERATING
			copy.rent_settled_at = copy.job_ends_at
		elif copy.is_upgrading() and copy.job_ends_at < now:
			continue  # 접속 사이에 레벨이 바뀌는 경우는 추정에서 제외 (영향 작음)
		var lot := data.get_lot(id)
		var uncapped := (now - copy.rent_settled_at) * Settlement.rate_milli_per_hour(data, lot, copy) / Settlement.UNITS_PER_WON
		lost += maxi(0, uncapped - Settlement.accrue(data, lot, copy, now))
	return lost


func _sample(s: PlayerState, now: int, csv: PackedStringArray, lost: int) -> void:
	var copy := PlayerState.from_dict(s.to_dict())
	CommandProcessor.tick(copy, data, now)
	var buildings := 0
	var levels := 0
	for l in copy.lots.values():
		if l.building != null:
			buildings += 1
			levels += l.building.level
	csv.append("%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d" % [
		(now - START) / HOUR, copy.cash, Progression.total_assets(copy, data), Settlement.total_net_per_hour(copy, data),
		copy.company_grade, copy.lots.size(), buildings, levels, int(copy.stats.get("rent_collected", 0)),
		int(copy.stats.get("total_spent", 0)), lost])


static func _mark(m: Dictionary, key: String, t: int, cond: bool) -> void:
	if cond and not m.has(key):
		m[key] = t


func print_summary(profile: String, r: Dictionary) -> void:
	var s: PlayerState = r.state
	var end := START + int(r.duration)
	CommandProcessor.tick(s, data, end)
	print("\n[%s] %s" % [profile, PROFILES[profile]])
	var order := ["first_small_shop", "first_multi_family", "first_collect", "first_upgrade", "assets_100k", "first_officetel",
		"grade_2", "first_rebuild", "first_apartment", "first_office", "all_lots_owned", "grade_3", "grade_4", "all_max_level", "first_no_goal"]
	var labels := {"first_small_shop": "첫 소형 상가 착공", "first_multi_family": "첫 다가구 착공", "first_collect": "첫 임대료 수령",
		"first_upgrade": "첫 업그레이드", "assets_100k": "총자산 10만 (오피스텔 해금)", "first_officetel": "첫 오피스텔 착공",
		"grade_2": "회사 등급 2 (25만)", "first_rebuild": "첫 재건축", "first_apartment": "첫 아파트 착공", "first_office": "첫 오피스 착공",
		"all_lots_owned": "10필지 모두 보유", "grade_3": "회사 등급 3 (200만)", "grade_4": "회사 등급 4 (1,500만)",
		"all_max_level": "모든 건물 최고 레벨 (MVP 콘텐츠 소진)", "first_no_goal": "처음으로 다음 목표가 없던 접속"}
	for k in order:
		var m: Dictionary = r.milestones
		print("  %-26s %s" % [labels[k], _fmt_time(int(m[k])) if m.has(k) else "— (기간 내 미달성)"])
	var core_loop := ["first_small_shop", "first_collect", "first_upgrade"].all(func(k): return r.milestones.has(k) and int(r.milestones[k]) <= 15 * 60)
	print("  15분 안에 매입→건설→수령→업그레이드: %s" % ("예" if core_loop else "아니오"))
	var collected := int(s.stats.get("rent_collected", 0))
	print("  종료 시점: 총자산 ₩%s, 순수익 ₩%s/시간, 등급 %d, 건물 %d채" % [
		Format.thousands(Progression.total_assets(s, data)), Format.thousands(Settlement.total_net_per_hour(s, data)), s.company_grade, _count_buildings(s)])
	print("  접속 후 다음 목표가 없던 비율: %.1f%% (%d / %d회)" % [100.0 * int(r.no_goal) / maxf(1.0, int(r.visits)), int(r.no_goal), int(r.visits)])
	print("  퀘스트·미션·출석 보상 ₩%s, 튜토리얼 %d/%d" % [Format.thousands(int(s.stats.get("quest_rewards", 0))), s.tutorial_index, data.tutorial().size()])
	print("  화폐 유입(수령 임대료) ₩%s / 유출(매입·건설·업그레이드) ₩%s / 보관 한도로 사라진 임대료 ₩%s (%.1f%%)" % [
		Format.thousands(collected), Format.thousands(int(s.stats.get("total_spent", 0))), Format.thousands(int(r.lost)),
		100.0 * int(r.lost) / maxf(1.0, collected + int(r.lost))])
	var levels := PackedStringArray()
	var ids := s.lots.keys()
	ids.sort()
	for id in ids:
		var b: BuildingState = s.lots[id].building
		if b != null:
			levels.append("%s %s Lv.%d" % [id, data.get_building(b.building_type).name, b.level])
	print("  보유: " + ", ".join(levels))


func _all_maxed(s: PlayerState) -> bool:
	if s.lots.size() < data.lots.size():
		return false
	for id in s.lots:
		var b: BuildingState = s.lots[id].building
		if b == null or b.level < UpgradeMath.max_level(data, data.get_lot(id)):
			return false
	return true


static func _count_buildings(s: PlayerState) -> int:
	var n := 0
	for l in s.lots.values():
		if l.building != null:
			n += 1
	return n


static func _fmt_time(sec: int) -> String:
	if sec < HOUR:
		return "%d분" % (sec / 60)
	if sec < 48 * HOUR:
		return "%.1f시간" % (sec / float(HOUR))
	return "%.1f일" % (sec / 86400.0)
