class_name DebugOverlay
extends CanvasLayer
## 개발용 오버레이: 성능 지표, 그래픽/시간대 전환, 새 게임(확인 필요), 조작 안내.
## F3 으로 표시/숨김. world 를 직접 참조하지 않는다.

var _fps: Label
var _draws: Label
var _prims: Label
var _quality_btn: Button
var _time_btn: Button
var _root: Control
var _confirm: ConfirmationDialog
var _stat_timer := 0.0


func _ready() -> void:
	layer = 10
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = AppTheme.get_theme()
	add_child(_root)
	_build_perf_panel()
	_build_help()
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


func _build_perf_panel() -> void:
	var panel := PanelContainer.new()
	panel.position = Vector2(16, 16)
	_root.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var title := Label.new()
	title.text = "DEV"
	title.theme_type_variation = "CaptionLabel"
	box.add_child(title)
	_fps = Label.new()
	_draws = Label.new()
	_prims = Label.new()
	for l in [_fps, _draws, _prims]:
		box.add_child(l)
	_quality_btn = _button(box, ViewSettings.cycle_quality)
	_time_btn = _button(box, ViewSettings.cycle_time_of_day)
	if OS.is_debug_build():
		var reset := _button(box, _ask_new_game)
		reset.text = "새 게임 (개발용)"
		_confirm = ConfirmationDialog.new()
		_confirm.title = "새 게임"
		_confirm.dialog_text = "저장된 진행 상황을 모두 지우고 처음부터 시작합니다.\n계속할까요?"
		_confirm.ok_button_text = "지우고 시작"
		_confirm.cancel_button_text = "취소"
		_confirm.confirmed.connect(GameService.new_game)
		_root.add_child(_confirm)


func _button(parent: Control, callback: Callable) -> Button:
	var b := Button.new()
	b.pressed.connect(callback)
	b.custom_minimum_size = Vector2(170, 40)
	parent.add_child(b)
	return b


func _ask_new_game() -> void:
	_confirm.popup_centered()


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


func _refresh_buttons() -> void:
	_quality_btn.text = "그래픽 품질: %s" % ViewSettings.quality_label()
	_time_btn.text = "시간대: %s" % ViewSettings.time_label()
