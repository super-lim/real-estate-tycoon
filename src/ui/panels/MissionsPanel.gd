class_name MissionsPanel
extends ModalPanel
## 일일 미션 3개 + 모두 완료 보너스 + 7일 출석.

func _ready() -> void:
	title_text = "미션 · 출석"
	width = 460
	super._ready()
	EventBus.state_changed.connect(func() -> void:
		if visible:
			refresh())


func _build() -> void:
	var s: PlayerState = GameService.state
	var d: GameData = DataRegistry.data
	var now: int = GameClock.now()
	# 출석
	var att := card()
	label("출석 보상 (7일 주기)", "StatValue", att)
	var days := HBoxContainer.new()
	days.add_theme_constant_override("separation", 4)
	att.add_child(days)
	var slot := Quests.attendance_slot(s)
	var can := Quests.can_claim_attendance(s, d, now)
	for i in 7:
		var l := Label.new()
		l.text = "%d일\n%s" % [i + 1, Format.money_short(Quests.attendance_reward(s, d, i))]
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size.x = 56
		l.theme_type_variation = "MoneyLabel" if (i == slot and can) else "CaptionLabel"
		days.add_child(l)
	if can:
		button("오늘 출석 보상 받기  ₩%s" % Format.thousands(Quests.attendance_reward(s, d, slot)), func() -> void: ModalPanel.run({"type": "claim_attendance"}), true, att)
	else:
		label("오늘 출석 완료 ✓  (다음 보상: %d일차)" % (slot + 1), "PositiveLabel", att)
	# 일일 미션
	label("일일 미션 — 초기화까지 %s" % Format.duration(Quests.seconds_to_reset(d, now)), "StatValue")
	var missions: Array = s.daily.get("missions", [])
	for i in missions.size():
		var m: Dictionary = missions[i]
		var box := card()
		label(str(m.title), "", box)
		var p := Quests.mission_progress(s, i)
		var bar := ProgressBar.new()
		bar.custom_minimum_size.y = 8
		bar.show_percentage = false
		bar.max_value = maxi(p[1], 1)
		bar.value = p[0]
		box.add_child(bar)
		var money := str(m.stat) == "rent_collected"
		row(("₩%s / ₩%s" % [Format.money_short(p[0]), Format.money_short(p[1])]) if money else "%d / %d" % p,
			"보상 ₩%s" % Format.thousands(int(m.reward)), "MoneyLabel", box)
		if bool(s.daily.claimed[i]):
			label("받음 ✓", "PositiveLabel", box)
		elif p[0] >= p[1]:
			var idx := i
			button("보상 받기", func() -> void: ModalPanel.run({"type": "claim_daily", "index": idx}), true, box)
	if not missions.is_empty():
		var bonus := card()
		row("세 미션 모두 완료 보너스", "₩%s" % Format.thousands(int(s.daily.get("bonus_reward", 0))), "MoneyLabel", bonus)
		if bool(s.daily.get("bonus_claimed", false)):
			label("받음 ✓", "PositiveLabel", bonus)
		elif Quests.all_missions_claimed(s):
			button("보너스 받기", func() -> void: ModalPanel.run({"type": "claim_daily_bonus"}), true, bonus)
		else:
			label("미션 보상을 모두 받으면 열립니다", "CaptionLabel", bonus)
	label("보상은 지금의 시간당 순수익에 맞춰 정해집니다 (최소 ₩%s)." % Format.thousands(int(d.quests.get("min_reward", 0))), "CaptionLabel")
