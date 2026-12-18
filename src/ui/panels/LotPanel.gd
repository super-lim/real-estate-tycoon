class_name LotPanel
extends PanelContainer
## 선택한 필지의 정보와 행동 패널.
##  - 미보유: 필지 정보 + [매입하기]
##  - 보유·빈 땅: 건축 가능한 건물 카드 (비용·기간·예상 순임대·회수 시간) + [건설 시작]
##  - 공사 중: 진행 바 + 남은 시간
##  - 운영 중: 미수령 임대료(실시간) + [임대료 받기], 수익 정보, 업그레이드 카드 / 업그레이드 진행
## 버튼이 비활성일 때는 항상 사유를 표시한다.

const RISK_LABELS := {"low": "낮음", "medium": "보통", "high": "높음"}
const WIDTH := 340
## 업그레이드 레벨에서 생기는 외관 변화 (building_visuals.json rules 키 → 설명)
const VISUAL_RULE_TEXT := {
	"premium_facade_level": "고급 외벽", "rooftop_level": "옥상 설비", "canopy_level": "캐노피·야간 조명",
	"setback_level": "상층부 셋백", "crown_level": "시그니처 루프",
}

var lot_id := ""
var _content: VBoxContainer
var _progress: ProgressBar
var _remaining: Label
var _rent_amount: Label
var _rent_bar: ProgressBar
var _rent_note: Label
var _collect_btn: Button
## 매각·재건축 확인 창 (GameHud 가 연결)
var confirm: ConfirmModal


func _ready() -> void:
	set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	offset_left = -WIDTH - 16
	offset_right = -16
	offset_top = 16
	offset_bottom = -16
	visible = false
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 8)
	scroll.add_child(_content)
	EventBus.lot_selected.connect(show_lot)
	EventBus.selection_cleared.connect(func() -> void: show_lot(""))
	EventBus.state_changed.connect(func() -> void: show_lot(lot_id))


func show_lot(id: String) -> void:
	lot_id = id
	var lot := DataRegistry.data.get_lot(id)
	visible = not lot.is_empty()
	_progress = null
	_remaining = null
	_rent_amount = null
	_collect_btn = null
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	if lot.is_empty():
		return
	var ls: LotState = GameService.state.get_lot(id)
	_header(lot, ls)
	_info_grid(lot, ls)
	_content.add_child(HSeparator.new())
	if ls == null:
		_section_buy(lot)
	elif ls.building == null:
		_section_build_options(lot)
		_content.add_child(HSeparator.new())
		_section_sell_rebuild(lot, ls)
	elif ls.building.is_constructing():
		_section_construction(ls.building)
	else:
		_section_operating(lot, ls.building)


func _process(_delta: float) -> void:
	if not visible:
		return
	var ls: LotState = GameService.state.get_lot(lot_id)
	if ls == null or ls.building == null:
		return
	var b := ls.building
	if _rent_amount != null:
		_update_rent(DataRegistry.data.get_lot(lot_id), b)
	if _progress == null or not b.is_busy():
		return
	var now := GameClock.now_precise()
	var total := maxf(float(b.job_ends_at - b.job_started_at), 1.0)
	_progress.value = clampf((now - b.job_started_at) / total * 100.0, 0.0, 100.0)
	_remaining.text = "남은 시간 %s" % Format.duration(ceili(b.job_ends_at - now))


# --- 공통 ---

func _header(lot: Dictionary, ls: LotState) -> void:
	var title := Label.new()
	title.text = "필지 %s" % lot.id
	title.theme_type_variation = "TitleLabel"
	_content.add_child(title)
	var district: Dictionary = DataRegistry.data.districts.get(str(lot.district), {})
	var status := "판매 중"
	if ls != null:
		status = "보유 중"
		if ls.building != null:
			status = "공사 중" if ls.building.is_constructing() else ("업그레이드 중" if ls.building.is_upgrading() else "운영 중")
	_caption("%s · %s" % [district.get("name", ""), status])


func _info_grid(lot: Dictionary, ls: LotState) -> void:
	var grid := _grid()
	_row(grid, "매입가" if ls == null else "토지 가치", "₩ " + Format.thousands(int(lot.price)), "MoneyLabel")
	_row(grid, "면적", "%s㎡" % Format.thousands(int(lot.area_sqm)))
	_row(grid, "수요 계수", "×%.2f" % float(lot.demand))
	_row(grid, "위험도", RISK_LABELS.get(str(lot.risk), str(lot.risk)))
	_row(grid, "최대 레벨", "Lv.%d" % int(lot.max_level))


# --- 상태별 ---

func _section_buy(lot: Dictionary) -> void:
	var cmd := {"type": "buy_lot", "lot_id": lot.id}
	_action_button("매입하기  ₩%s" % Format.thousands(int(lot.price)), cmd)
	_analysis(lot)


## 사업성 분석: 건물 종류별 총 투자(토지+건설), 순임대, 회수 기간, 최고 레벨 순임대
func _analysis(lot: Dictionary) -> void:
	var data: GameData = DataRegistry.data
	var t := Label.new()
	t.text = "사업성 분석"
	t.theme_type_variation = "StatValue"
	_content.add_child(t)
	var max_lv := UpgradeMath.max_level(data, lot)
	for type_id in lot.get("allowed_types", []):
		var def := data.get_building(str(type_id))
		var box := _mini_card()
		var name_l := Label.new()
		name_l.text = str(def.name)
		box.add_child(name_l)
		var g := GridContainer.new()
		g.columns = 2
		g.add_theme_constant_override("h_separation", 16)
		box.add_child(g)
		var total := int(lot.price) + int(def.construction_cost)
		var net := RentMath.net_per_hour(data, lot, str(type_id), 1)
		_row(g, "총 투자 (토지+건설)", "₩ " + Format.thousands(total), "MoneyLabel")
		_row(g, "순임대 Lv.1", "₩ %s / 시간" % Format.thousands(int(net)), "PositiveLabel")
		_row(g, "총 투자 회수", "약 %.1f시간" % (total / net) if net > 0.0 else "—")
		_row(g, "순임대 Lv.%d" % max_lv, "₩ %s / 시간" % Format.money_short(int(RentMath.net_per_hour(data, lot, str(type_id), max_lv))))
		var unlock := Progression.unlock_status(GameService.state, data, str(type_id))
		if not unlock.unlocked:
			var why := Label.new()
			why.text = "🔒 " + ErrorCodes.message(unlock.error, unlock.params)
			why.theme_type_variation = "ErrorLabel"
			box.add_child(why)


func _section_build_options(lot: Dictionary) -> void:
	var t := Label.new()
	t.text = "건설할 건물 선택"
	t.theme_type_variation = "StatValue"
	_content.add_child(t)
	var data: GameData = DataRegistry.data
	for type_id in lot.get("allowed_types", []):
		var def := data.get_building(str(type_id))
		var card := PanelContainer.new()
		card.theme_type_variation = "Card"
		_content.add_child(card)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 6)
		card.add_child(box)
		var name_l := Label.new()
		name_l.text = str(def.name)
		name_l.theme_type_variation = "StatValue"
		box.add_child(name_l)
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 16)
		box.add_child(grid)
		var net := RentMath.net_per_hour(data, lot, str(type_id), 1)
		_row(grid, "건설비", "₩ " + Format.thousands(int(def.construction_cost)), "MoneyLabel")
		_row(grid, "건설 기간", Format.duration(Progression.build_time(GameService.state, data, str(type_id))))
		_row(grid, "예상 순임대", "₩ %s / 시간" % Format.thousands(int(net)), "PositiveLabel")
		_row(grid, "건설비 회수", "약 %.1f시간" % RentMath.payback_hours(data, lot, str(type_id)))
		var cmd := {"type": "start_construction", "lot_id": lot.id, "building_type": type_id}
		_action_button("건설 시작", cmd, box)


func _section_construction(b: BuildingState) -> void:
	var def := DataRegistry.data.get_building(b.building_type)
	var t := Label.new()
	t.text = "%s 공사 중" % def.get("name", "")
	t.theme_type_variation = "StatValue"
	_content.add_child(t)
	_progress = ProgressBar.new()
	_progress.custom_minimum_size.y = 22
	_progress.show_percentage = true
	_content.add_child(_progress)
	_remaining = Label.new()
	_content.add_child(_remaining)
	_caption("준공되면 임대가 시작됩니다. 게임을 꺼도 공사는 계속 진행됩니다.")
	_process(0.0)


func _section_operating(lot: Dictionary, b: BuildingState) -> void:
	var data: GameData = DataRegistry.data
	var def := data.get_building(b.building_type)
	var t := Label.new()
	t.text = "%s  Lv.%d / %d" % [def.get("name", ""), b.level, UpgradeMath.max_level(data, lot)]
	t.theme_type_variation = "StatValue"
	_content.add_child(t)
	_rent_card(lot, b)
	var grid := _grid()
	var gross := RentMath.gross_per_hour(data, lot, b.building_type, b.level)
	var maint := RentMath.maintenance_per_hour(data, b.building_type, b.level)
	_row(grid, "순임대", "₩ %s / 시간" % Format.thousands(int(gross - maint)), "PositiveLabel")
	_row(grid, "임대료 − 유지비", "%s − %s" % [Format.thousands(int(gross)), Format.thousands(int(maint))])
	_row(grid, "입주율", "%d%%" % roundi(RentMath.occupancy(data, lot) * 100.0))
	_row(grid, "누적 투자", "₩ " + Format.thousands(b.invested_total))
	_row(grid, "건물 가치", "₩ " + Format.thousands(Progression.building_value(data, b)))
	_content.add_child(HSeparator.new())
	if b.is_upgrading():
		_section_upgrading(b)
	elif b.level >= UpgradeMath.max_level(data, lot):
		_caption("최고 레벨에 도달했습니다. 더 큰 수익은 재건축(상위 건물)이나 더 큰 필지에서 나옵니다.")
	else:
		_upgrade_card(lot, b)
	_content.add_child(HSeparator.new())
	_performance(lot, GameService.state.get_lot(lot.id))
	_content.add_child(HSeparator.new())
	_section_sell_rebuild(lot, GameService.state.get_lot(lot.id))


## 투자 성과: 이 필지에 들인 돈 vs 받은 임대료 + 지금 팔면 받을 돈
func _performance(lot: Dictionary, ls: LotState) -> void:
	var t := Label.new()
	t.text = "투자 성과"
	t.theme_type_variation = "StatValue"
	_content.add_child(t)
	var g := _grid()
	var invested := ls.purchase_price + ls.building.invested_total
	var sale := CommandProcessor.sale_price(GameService.state, DataRegistry.data, lot.id)
	var profit := sale + ls.rent_collected_total - invested
	_row(g, "총 투자 (현재 건물)", "₩ " + Format.thousands(invested))
	_row(g, "받은 임대료 (누적)", "₩ " + Format.thousands(ls.rent_collected_total), "PositiveLabel")
	_row(g, "투자 회수율", "%d%%" % roundi(100.0 * ls.rent_collected_total / maxf(1.0, invested)))
	_row(g, "지금 매각 시", "₩ " + Format.thousands(sale))
	_row(g, "매각 시 손익", ("+₩ " if profit >= 0 else "−₩ ") + Format.thousands(absi(profit)), "PositiveLabel" if profit >= 0 else "ErrorLabel")


## 매각·재건축: 등급 2 이전에는 안내만, 이후에는 확인 창을 거쳐 실행
func _section_sell_rebuild(lot: Dictionary, ls: LotState) -> void:
	var data: GameData = DataRegistry.data
	var state: PlayerState = GameService.state
	var t := Label.new()
	t.text = "매각 · 재건축"
	t.theme_type_variation = "StatValue"
	_content.add_child(t)
	if not Progression.has_feature(state, data, "sell"):
		var g := Progression.feature_grade(data, "sell")
		_caption("🔒 회사 등급 %d(%s)부터 매각과 재건축을 할 수 있습니다." % [g, Progression.grade_info(data, g).get("name", "")])
		return
	var sale := CommandProcessor.sale_price(state, data, lot.id)
	var fee := roundi(float(data.economy.get("sale_fee_ratio", 0.0)) * 100.0)
	_caption("매각가 = (토지 가치 + 건물 가치) − 거래 비용 %d%%. 받지 않은 임대료는 함께 받습니다." % fee)
	var sell_cmd := {"type": "sell_lot", "lot_id": lot.id}
	var id := str(lot.id)
	_confirm_button("매각하기  ₩%s" % Format.thousands(sale), sell_cmd, func() -> void:
		confirm.ask("필지 %s 매각" % id, PackedStringArray([
			"받는 금액: ₩%s (+ 미수령 임대료)" % Format.thousands(CommandProcessor.sale_price(GameService.state, DataRegistry.data, id)),
			"⚠ 필지와 건물이 모두 시장에 나갑니다. 다시 사려면 매입가를 내야 합니다."]),
			"매각하기", func() -> void: ModalPanel.run(sell_cmd)), false)
	if ls.building == null or not Progression.has_feature(state, data, "rebuild"):
		return
	var b := ls.building
	var others: Array = (lot.get("allowed_types", []) as Array).filter(func(x): return str(x) != b.building_type)
	if others.is_empty():
		return
	var cur_net := RentMath.net_per_hour(data, lot, b.building_type, b.level)
	var demolish := CommandProcessor.demolish_cost(data, b)
	for type_id in others:
		var def := data.get_building(str(type_id))
		var box := _mini_card()
		var name_l := Label.new()
		name_l.text = "재건축: %s" % def.name
		box.add_child(name_l)
		var g := GridContainer.new()
		g.columns = 2
		g.add_theme_constant_override("h_separation", 16)
		box.add_child(g)
		var cost := CommandProcessor.rebuild_cost(state, data, lot.id, str(type_id))
		var net1 := RentMath.net_per_hour(data, lot, str(type_id), 1)
		var diff := net1 - cur_net
		_row(g, "철거비 + 건설비", "₩ %s + %s" % [Format.thousands(demolish), Format.thousands(int(def.construction_cost))], "MoneyLabel")
		_row(g, "순임대 (Lv.1)", "%s₩ %s / 시간" % ["+" if diff >= 0 else "−", Format.thousands(absi(int(diff)))], "PositiveLabel" if diff >= 0 else "ErrorLabel")
		_row(g, "최고 레벨 순임대", "₩ %s / 시간" % Format.money_short(int(RentMath.net_per_hour(data, lot, str(type_id), UpgradeMath.max_level(data, lot)))))
		var cmd := {"type": "rebuild", "lot_id": lot.id, "building_type": type_id}
		var tname := str(def.name)
		var old_name := str(data.get_building(b.building_type).name)
		var lost := Progression.building_value(data, b)
		_confirm_button("재건축  ₩%s" % Format.thousands(cost), cmd, func() -> void:
			confirm.ask("%s → %s 재건축" % [old_name, tname], PackedStringArray([
				"비용: ₩%s (철거 ₩%s 포함)" % [Format.thousands(cost), Format.thousands(demolish)],
				"⚠ 기존 %s Lv.%d (가치 ₩%s)은 철거되어 사라집니다. 새 건물은 Lv.1부터 공사합니다." % [old_name, b.level, Format.thousands(lost)]]),
				"재건축하기", func() -> void: ModalPanel.run(cmd)), true, box)


## 미수령 임대료 카드: 금액·보관 한도 바는 _process 에서 실시간 갱신
func _rent_card(lot: Dictionary, b: BuildingState) -> void:
	var card := PanelContainer.new()
	card.theme_type_variation = "Card"
	_content.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)
	var cap_l := Label.new()
	cap_l.text = "미수령 임대료"
	cap_l.theme_type_variation = "CaptionLabel"
	box.add_child(cap_l)
	_rent_amount = Label.new()
	_rent_amount.theme_type_variation = "MoneyLabel"
	_rent_amount.add_theme_font_size_override("font_size", 22)
	box.add_child(_rent_amount)
	_rent_bar = ProgressBar.new()
	_rent_bar.custom_minimum_size.y = 8
	_rent_bar.show_percentage = false
	box.add_child(_rent_bar)
	_rent_note = Label.new()
	_rent_note.theme_type_variation = "CaptionLabel"
	_rent_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_rent_note)
	_collect_btn = Button.new()
	_collect_btn.text = "임대료 받기"
	_collect_btn.theme_type_variation = "PrimaryButton"
	_collect_btn.custom_minimum_size.y = UiTokens.TOUCH_MIN
	box.add_child(_collect_btn)
	var id := lot_id
	_collect_btn.pressed.connect(func() -> void:
		var r := GameService.execute({"type": "collect_rent", "lot_id": id})
		if not r.ok:
			EventBus.toast.emit(r.message(), "error"))
	_update_rent(lot, b)


func _update_rent(lot: Dictionary, b: BuildingState) -> void:
	var data: GameData = DataRegistry.data
	var cap := Settlement.buffer_cap(data, lot, b)
	var buf := b.rent_buffer
	_rent_amount.text = "₩ " + Format.thousands(buf)
	_rent_bar.max_value = maxi(cap, 1)
	_rent_bar.value = buf
	var hours := Settlement.cap_hours(data)
	if cap > 0 and buf >= cap:
		_rent_note.text = "보관 한도(%d시간분)가 가득 찼습니다. 받아야 다시 쌓입니다." % hours
		_rent_note.theme_type_variation = "ErrorLabel"
	else:
		_rent_note.text = "보관 한도 ₩%s (%d시간분)" % [Format.thousands(cap), hours]
		_rent_note.theme_type_variation = "CaptionLabel"
	_collect_btn.disabled = buf <= 0


func _upgrade_card(lot: Dictionary, b: BuildingState) -> void:
	var data: GameData = DataRegistry.data
	var card := PanelContainer.new()
	card.theme_type_variation = "Card"
	_content.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)
	var name_l := Label.new()
	name_l.text = "업그레이드  Lv.%d → Lv.%d" % [b.level, b.level + 1]
	name_l.theme_type_variation = "StatValue"
	box.add_child(name_l)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	box.add_child(grid)
	var cost := UpgradeMath.cost(data, b.building_type, b.level)
	var gain := UpgradeMath.net_gain_per_hour(data, lot, b.building_type, b.level)
	_row(grid, "비용", "₩ " + Format.thousands(cost), "MoneyLabel")
	_row(grid, "기간", Format.duration(Progression.upgrade_time(GameService.state, data, b.building_type, b.level)))
	_row(grid, "순임대 증가", "+₩ %s / 시간" % Format.thousands(int(gain)), "PositiveLabel")
	_row(grid, "비용 회수", "약 %.1f시간" % (cost / gain) if gain > 0.0 else "—")
	_row(grid, "외관 변화", visual_change_text(data, b.building_type, b.level + 1))
	_action_button("업그레이드  ₩%s" % Format.thousands(cost), {"type": "start_upgrade", "lot_id": lot.id}, box)


func _section_upgrading(b: BuildingState) -> void:
	var t := Label.new()
	t.text = "Lv.%d 업그레이드 중" % (b.level + 1)
	t.theme_type_variation = "StatValue"
	_content.add_child(t)
	_progress = ProgressBar.new()
	_progress.custom_minimum_size.y = 22
	_progress.show_percentage = true
	_content.add_child(_progress)
	_remaining = Label.new()
	_content.add_child(_remaining)
	_caption("업그레이드 중에도 현재 레벨의 임대료는 계속 들어옵니다.")
	_process(0.0)


## 다음 레벨에서 바뀌는 외관 설명 (층수 + 새 장식)
static func visual_change_text(data: GameData, building_id: String, next_level: int) -> String:
	var parts := PackedStringArray()
	var floors: Array = data.get_visual(building_id).get("floors", [])
	if next_level >= 2 and next_level <= floors.size():
		var diff := int(floors[next_level - 1]) - int(floors[next_level - 2])
		if diff > 0:
			parts.append("%d층 → %d층" % [int(floors[next_level - 2]), int(floors[next_level - 1])])
	for key in VISUAL_RULE_TEXT:
		if int(data.visual_rules.get(key, 0)) == next_level:
			parts.append(VISUAL_RULE_TEXT[key])
	return ", ".join(parts) if not parts.is_empty() else "외벽 디테일"


# --- 도우미 ---

## 실행 버튼: 검증 실패 시 비활성 + 사유 표시. 누르면 커맨드 실행.
func _action_button(text: String, cmd: Dictionary, parent: Control = null) -> void:
	var host := parent if parent != null else _content
	var btn := Button.new()
	btn.text = text
	btn.theme_type_variation = "PrimaryButton"
	btn.custom_minimum_size.y = UiTokens.TOUCH_MIN
	host.add_child(btn)
	var check := GameService.check(cmd)
	if not check.ok:
		btn.disabled = true
		var why := Label.new()
		why.text = check.message()
		why.theme_type_variation = "ErrorLabel"
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		host.add_child(why)
	btn.pressed.connect(func() -> void:
		var r := GameService.execute(cmd)
		if not r.ok:
			EventBus.toast.emit(r.message(), "error"))


## 확인 창을 거치는 버튼: 검증 실패 시 비활성 + 사유 표시
func _confirm_button(text: String, cmd: Dictionary, on_press: Callable, primary := true, parent: Control = null) -> void:
	var host := parent if parent != null else _content
	var btn := Button.new()
	btn.text = text
	if primary:
		btn.theme_type_variation = "PrimaryButton"
	btn.custom_minimum_size.y = UiTokens.TOUCH_MIN
	host.add_child(btn)
	var check := GameService.check(cmd)
	if not check.ok:
		btn.disabled = true
		var why := Label.new()
		why.text = check.message()
		why.theme_type_variation = "ErrorLabel"
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		host.add_child(why)
	btn.pressed.connect(on_press)


func _mini_card() -> VBoxContainer:
	var card := PanelContainer.new()
	card.theme_type_variation = "Card"
	_content.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	card.add_child(box)
	return box


func _caption(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "CaptionLabel"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(l)


func _grid() -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 16)
	g.add_theme_constant_override("v_separation", 4)
	_content.add_child(g)
	return g


func _row(grid: GridContainer, label: String, value: String, variation: String = "") -> void:
	var l := Label.new()
	l.text = label
	l.theme_type_variation = "CaptionLabel"
	grid.add_child(l)
	var v := Label.new()
	v.text = value
	if variation != "":
		v.theme_type_variation = variation
	grid.add_child(v)

