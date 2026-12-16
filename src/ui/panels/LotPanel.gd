class_name LotPanel
extends PanelContainer
## 선택한 필지의 정보와 행동 패널.
##  - 미보유: 필지 정보 + [매입하기]
##  - 보유·빈 땅: 건축 가능한 건물 카드 (비용·기간·예상 순임대·회수 시간) + [건설 시작]
##  - 공사 중: 진행 바 + 남은 시간
##  - 운영 중: 건물 정보 (임대 수령·업그레이드는 4단계)
## 버튼이 비활성일 때는 항상 사유를 표시한다.

const RISK_LABELS := {"low": "낮음", "medium": "보통", "high": "높음"}
const WIDTH := 340

var lot_id := ""
var _content: VBoxContainer
var _progress: ProgressBar
var _remaining: Label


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
	elif ls.building.is_busy():
		_section_construction(ls.building)
	else:
		_section_operating(lot, ls.building)


func _process(_delta: float) -> void:
	if _progress == null or not visible:
		return
	var ls: LotState = GameService.state.get_lot(lot_id)
	if ls == null or ls.building == null or not ls.building.is_busy():
		return
	var b := ls.building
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
			status = "공사 중" if ls.building.is_busy() else "운영 중"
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
	_caption("건축 가능: " + ", ".join(_building_names(lot)))
	_action_button("매입하기  ₩%s" % Format.thousands(int(lot.price)), cmd)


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
		_row(grid, "건설 기간", Format.duration(int(def.build_time_sec)))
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
	t.text = "%s  Lv.%d" % [def.get("name", ""), b.level]
	t.theme_type_variation = "StatValue"
	_content.add_child(t)
	var grid := _grid()
	_row(grid, "예상 순임대", "₩ %s / 시간" % Format.thousands(int(RentMath.net_per_hour(data, lot, b.building_type, b.level))), "PositiveLabel")
	_row(grid, "입주율(예상)", "%d%%" % roundi(RentMath.occupancy(data, lot) * 100.0))
	_row(grid, "누적 투자", "₩ " + Format.thousands(b.invested_total))
	_row(grid, "준공", Time.get_datetime_string_from_unix_time(b.job_ends_at + _tz_offset(), true))
	_caption("임대수익 수령과 업그레이드는 다음 업데이트(4단계)에서 추가됩니다.")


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


func _building_names(lot: Dictionary) -> PackedStringArray:
	var names := PackedStringArray()
	for t in lot.get("allowed_types", []):
		names.append(str(DataRegistry.data.get_building(str(t)).get("name", t)))
	return names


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


static func _tz_offset() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60
