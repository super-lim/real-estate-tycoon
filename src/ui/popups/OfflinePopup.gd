class_name OfflinePopup
extends Control
## 접속 시 "부재 중 결과" 팝업. GameService.offline_report 를 표시하고 [모두 받기]로 일괄 수령.
## (보상형 광고 2배 옵션은 9단계에서 실제 광고 연동과 함께 추가 — 지금은 표시하지 않는다)

const WIDTH := 400

var report: Dictionary = {}
var _box: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP  # 뒤의 3D 화면 클릭 차단
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = WIDTH
	center.add_child(panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	panel.add_child(_box)
	EventBus.offline_report.connect(open)
	_open_initial.call_deferred()


func _open_initial() -> void:
	if not GameService.offline_report.is_empty():
		open(GameService.offline_report)


## 빈 보고를 받으면 닫는다 (새 게임 등)
func open(p_report: Dictionary) -> void:
	report = p_report
	if report.is_empty():
		visible = false
		return
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	var title := Label.new()
	title.text = "다시 오신 것을 환영합니다"
	title.theme_type_variation = "TitleLabel"
	_box.add_child(title)
	_line("자리를 비운 시간", Format.duration(int(report.get("away_sec", 0))))
	var earned := Label.new()
	earned.text = "+₩ " + Format.thousands(int(report.get("rent_gained", 0)))
	earned.theme_type_variation = "MoneyLabel"
	earned.add_theme_font_size_override("font_size", UiTokens.FONT_DISPLAY)
	_box.add_child(_caption("그동안 쌓인 임대료"))
	_box.add_child(earned)
	if int(report.get("completed", 0)) > 0:
		_line("준공된 건물", "%d채" % int(report.completed))
	if int(report.get("upgraded", 0)) > 0:
		_line("완료된 업그레이드", "%d건" % int(report.upgraded))
	if int(report.get("capped", 0)) > 0:
		var warn := _caption("건물 %d채는 보관 한도(%d시간분)가 가득 차 더 쌓이지 못했습니다. 자주 받을수록 더 많이 법니다." % [int(report.capped), Settlement.cap_hours(DataRegistry.data)])
		warn.theme_type_variation = "ErrorLabel"
		_box.add_child(warn)
	var collectable := int(report.get("collectable", 0))
	if collectable > 0:
		var btn := Button.new()
		btn.text = "모두 받기  ₩%s" % Format.thousands(collectable)
		btn.theme_type_variation = "PrimaryButton"
		btn.custom_minimum_size.y = UiTokens.TOUCH_MIN
		btn.pressed.connect(_collect)
		_box.add_child(btn)
	var close := Button.new()
	close.text = "나중에 받기" if collectable > 0 else "확인"
	close.custom_minimum_size.y = UiTokens.TOUCH_MIN
	close.pressed.connect(close_popup)
	_box.add_child(close)
	visible = true


func close_popup() -> void:
	visible = false
	GameService.offline_report = {}


func _collect() -> void:
	var r = GameService.execute({"type": "collect_all"})
	if not r.ok:
		EventBus.toast.emit(r.message(), "error")
	close_popup()


func _line(label: String, value: String) -> void:
	var row := HBoxContainer.new()
	var l := _caption(label)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var v := Label.new()
	v.text = value
	v.theme_type_variation = "StatValue"
	row.add_child(v)
	_box.add_child(row)


func _caption(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "CaptionLabel"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
