class_name CompanyPanel
extends ModalPanel
## 내 회사: 회사 등급과 혜택, 다음 등급 진행률, 보유 자산 목록 (눌러서 해당 필지로 이동).

func _ready() -> void:
	title_text = "내 회사"
	width = 480
	super._ready()
	EventBus.state_changed.connect(func() -> void:
		if visible:
			refresh())


func _build() -> void:
	var s: PlayerState = GameService.state
	var d: GameData = DataRegistry.data
	# 등급
	var g := card()
	var info := Progression.grade_info(d, s.company_grade)
	label("회사 등급 %d · %s" % [s.company_grade, info.get("name", "")], "StatValue", g)
	var nxt := Progression.next_grade(d, s.company_grade)
	if not nxt.is_empty():
		var bar := ProgressBar.new()
		bar.custom_minimum_size.y = 10
		bar.show_percentage = false
		bar.max_value = 1.0
		bar.step = 0.001
		bar.value = Progression.next_grade_progress(s, d)
		g.add_child(bar)
		row("다음: %s" % nxt.name, "총자산 ₩%s / ₩%s" % [Format.money_short(GameService.total_assets()), Format.money_short(int(nxt.min_total_assets))], "", g)
	for gr in d.economy.get("company_grades", []):
		var perks := Progression.perk_text(gr)
		var mark := "✓ " if int(gr.grade) <= s.company_grade else "   "
		row("%s%d. %s (₩%s)" % [mark, int(gr.grade), gr.name, Format.money_short(int(gr.min_total_assets))], perks if perks != "" else "—",
			"PositiveLabel" if int(gr.grade) <= s.company_grade else "CaptionLabel", g)
	row("건설 슬롯", "%d개" % Progression.max_jobs(s, d), "", g)
	# 자산 요약
	var sum := card()
	label("보유 자산", "StatValue", sum)
	row("보유 필지", "%d / %d" % [s.lots.size(), d.lots.size()], "", sum)
	row("시간당 순수익", "₩ %s" % Format.thousands(GameService.net_per_hour()), "PositiveLabel", sum)
	row("미수령 임대료", "₩ %s" % Format.thousands(GameService.uncollected()), "MoneyLabel", sum)
	row("총자산", "₩ %s" % Format.thousands(GameService.total_assets()), "", sum)
	row("누적 받은 임대료", "₩ %s" % Format.thousands(int(s.stats.get("rent_collected", 0))), "", sum)
	# 필지 목록
	var ids := s.lots.keys()
	ids.sort()
	if ids.is_empty():
		label("아직 보유한 필지가 없습니다. 판매 표지판이 있는 필지를 눌러 매입해 보세요.", "CaptionLabel")
	for id in ids:
		var l: LotState = s.lots[id]
		var box := card()
		var b := l.building
		var title := "%s · 빈 땅" % id
		var detail := "토지 가치 ₩%s" % Format.thousands(Progression.land_value(d, id))
		if b != null:
			var status := "공사 중" if b.is_constructing() else ("업그레이드 중" if b.is_upgrading() else "운영 중")
			title = "%s · %s Lv.%d · %s" % [id, d.get_building(b.building_type).name, b.level, status]
			detail = "₩%s/시간 · 미수령 ₩%s" % [Format.thousands(Settlement.rate_milli_per_hour(d, d.get_lot(id), b) / 1000) if Settlement.earns_rent(b) else "0", Format.thousands(b.rent_buffer)]
		row(title, "", "", box)
		var h := row(detail, "", "", box)
		var go := Button.new()
		go.text = "보기"
		go.custom_minimum_size = Vector2(64, UiTokens.TOUCH_MIN - 8)
		var lot_id := str(id)
		go.pressed.connect(func() -> void:
			close()
			EventBus.select_lot_requested.emit(lot_id))
		h.add_child(go)
