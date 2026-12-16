class_name DebugOverlay
extends CanvasLayer
## 개발용 오버레이: 성능 지표, 그래픽/시간대 전환, 선택 필지 정보, 조작 안내.
## F3 으로 표시/숨김. world 를 직접 참조하지 않고 EventBus/ViewSettings/DataRegistry 만 사용한다.

const RISK_LABELS := {"low": "낮음", "medium": "보통", "high": "높음"}

var _fps: Label
var _draws: Label
var _prims: Label
var _quality_btn: Button
var _time_btn: Button
var _lot_panel: PanelContainer
var _lot_title: Label
var _lot_sub: Label
var _lot_rows: GridContainer
var _lot_preview: Label
var _toast: Label
var _root: Control
var _previews: Dictionary = {}
var _current_lot := ""
var _stat_timer := 0.0
var _toast_timer := 0.0


func _ready() -> void:
	layer = 10
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = AppTheme.get_theme()
	add_child(_root)
	_build_perf_panel()
	_build_lot_panel()
	_build_help()
	_build_toast()
	EventBus.lot_selected.connect(_show_lot)
	EventBus.selection_cleared.connect(func() -> void: _show_lot(""))
	EventBus.dev_message.connect(_show_toast)
	EventBus.dev_preview_changed.connect(_on_preview_changed)
	ViewSettings.quality_changed.connect(func(_p: String) -> void: _refresh_buttons())
	ViewSettings.time_of_day_changed.connect(func(_t: String) -> void: _refresh_buttons())
	_refresh_buttons()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_F3:
				_root.visible = not _root.visible
			KEY_T:
				ViewSettings.cycle_time_of_day()
			KEY_G:
				ViewSettings.cycle_quality()


func _process(delta: float) -> void:
	_stat_timer -= delta
	if _stat_timer <= 0.0:
		_stat_timer = 0.25
		_fps.text = "FPS  %d" % Engine.get_frames_per_second()
		_draws.text = "드로우콜  %d" % Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		_prims.text = "폴리곤  %s" % Format.thousands(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	if _toast_timer > 0.0:
		_toast_timer -= delta
		_toast.modulate.a = clampf(_toast_timer / 0.4, 0.0, 1.0)
		if _toast_timer <= 0.0:
			_toast.visible = false


func _build_perf_panel() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 16)
	_root.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var title := Label.new()
	title.text = "DEV · 3D 프로토타입"
	title.theme_type_variation = "CaptionLabel"
	box.add_child(title)
	_fps = Label.new()
	_draws = Label.new()
	_prims = Label.new()
	for l in [_fps, _draws, _prims]:
		box.add_child(l)
	_quality_btn = Button.new()
	_quality_btn.pressed.connect(ViewSettings.cycle_quality)
	_quality_btn.custom_minimum_size = Vector2(170, 40)
	box.add_child(_quality_btn)
	_time_btn = Button.new()
	_time_btn.pressed.connect(ViewSettings.cycle_time_of_day)
	_time_btn.custom_minimum_size = Vector2(170, 40)
	box.add_child(_time_btn)


func _build_lot_panel() -> void:
	_lot_panel = PanelContainer.new()
	_lot_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_lot_panel.offset_left = -316
	_lot_panel.offset_right = -16
	_lot_panel.offset_top = 16
	_lot_panel.custom_minimum_size = Vector2(300, 0)
	_lot_panel.visible = false
	_root.add_child(_lot_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_lot_panel.add_child(box)
	_lot_title = Label.new()
	_lot_title.theme_type_variation = "TitleLabel"
	box.add_child(_lot_title)
	_lot_sub = Label.new()
	_lot_sub.theme_type_variation = "CaptionLabel"
	box.add_child(_lot_sub)
	var sep := HSeparator.new()
	box.add_child(sep)
	_lot_rows = GridContainer.new()
	_lot_rows.columns = 2
	_lot_rows.add_theme_constant_override("h_separation", 16)
	_lot_rows.add_theme_constant_override("v_separation", 6)
	box.add_child(_lot_rows)
	_lot_preview = Label.new()
	_lot_preview.theme_type_variation = "CaptionLabel"
	_lot_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_lot_preview)


func _build_help() -> void:
	var help := Label.new()
	help.theme_type_variation = "CaptionLabel"
	help.text = "이동: 드래그 / WASD   회전: 우클릭 드래그 / Q·E   줌: 휠 / 핀치 / +·−\n선택: 클릭·탭   해제: Esc   시간대: T   그래픽: G   오버레이: F3"
	help.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help.offset_left = 16
	help.offset_top = -56
	help.offset_bottom = -12
	help.add_theme_color_override("font_outline_color", UiTokens.BG_BASE)
	help.add_theme_constant_override("outline_size", 6)
	_root.add_child(help)


func _build_toast() -> void:
	_toast = Label.new()
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.offset_top = 24
	_toast.offset_left = -300
	_toast.offset_right = 300
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_color_override("font_color", UiTokens.WARNING)
	_toast.add_theme_color_override("font_outline_color", UiTokens.BG_BASE)
	_toast.add_theme_constant_override("outline_size", 8)
	_toast.visible = false
	_root.add_child(_toast)


func _refresh_buttons() -> void:
	_quality_btn.text = "그래픽 품질: %s" % ViewSettings.quality_label()
	_time_btn.text = "시간대: %s" % ViewSettings.time_label()


func _show_toast(text: String) -> void:
	_toast.text = text
	_toast.visible = true
	_toast.modulate.a = 1.0
	_toast_timer = 2.5


func _on_preview_changed(lot_id: String, building_type: String, level: int) -> void:
	if building_type == "":
		_previews.erase(lot_id)
	else:
		_previews[lot_id] = {"type": building_type, "level": level}
	if lot_id == _current_lot:
		_show_lot(lot_id)


func _show_lot(lot_id: String) -> void:
	_current_lot = lot_id
	var data: GameData = DataRegistry.data
	var lot := data.get_lot(lot_id)
	_lot_panel.visible = not lot.is_empty()
	if lot.is_empty():
		return
	var district: Dictionary = data.districts.get(str(lot.district), {})
	_lot_title.text = "필지 %s" % lot_id
	_lot_sub.text = "%s · %s" % [district.get("name", ""), "판매 중"]
	for c in _lot_rows.get_children():
		c.queue_free()
	var names := PackedStringArray()
	for t in lot.get("allowed_types", []):
		names.append(str(data.get_building(str(t)).get("name", t)))
	_add_row("매입가", "₩ " + Format.thousands(int(lot.price)), "MoneyLabel")
	_add_row("면적", "%s㎡" % Format.thousands(int(lot.area_sqm)))
	_add_row("수요 계수", "×%.2f" % float(lot.demand))
	_add_row("위험도", RISK_LABELS.get(str(lot.risk), str(lot.risk)))
	_add_row("최대 레벨", "Lv.%d" % int(lot.max_level))
	_add_row("건축 가능", ", ".join(names))
	var hint := "건물 미리보기(개발용): 1 상가 · 2 다가구 · 3 오피스텔 · 4 아파트 · 5 오피스 · [ ] 레벨 · 0 제거"
	var p: Dictionary = _previews.get(lot_id, {})
	if not p.is_empty():
		_lot_preview.text = "미리보기: %s Lv.%d\n%s" % [data.get_building(p.type).get("name", p.type), p.level, hint]
	else:
		_lot_preview.text = hint


func _add_row(label: String, value: String, variation: String = "") -> void:
	var l := Label.new()
	l.text = label
	l.theme_type_variation = "CaptionLabel"
	_lot_rows.add_child(l)
	var v := Label.new()
	v.text = value
	v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.custom_minimum_size.x = 170
	if variation != "":
		v.theme_type_variation = variation
	_lot_rows.add_child(v)
