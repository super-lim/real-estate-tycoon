class_name ModalPanel
extends Control
## 화면 가운데 모달 창의 공통 틀: 어두운 배경(뒤 클릭 차단) + 제목 + [닫기] + 스크롤 내용.
## 하위 클래스는 _build() 에서 content 에 내용을 채운다. open() 할 때마다 다시 만든다.

var width := 440
var max_height := 600
var title_text := ""
var content: VBoxContainer
var _title: Label
var _scroll: ScrollContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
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
	panel.custom_minimum_size.x = width
	center.add_child(panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	panel.add_child(outer)
	var header := HBoxContainer.new()
	outer.add_child(header)
	_title = Label.new()
	_title.theme_type_variation = "TitleLabel"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	var close_btn := Button.new()
	close_btn.text = "닫기"
	close_btn.custom_minimum_size = Vector2(72, UiTokens.TOUCH_MIN - 8)
	close_btn.pressed.connect(close)
	header.add_child(close_btn)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(_scroll)
	content = VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 8)
	_scroll.add_child(content)


func open() -> void:
	refresh()
	visible = true


func close() -> void:
	visible = false


## 내용 다시 만들기 (열려 있을 때 상태가 바뀌면 호출)
func refresh() -> void:
	for c in content.get_children():
		content.remove_child(c)
		c.queue_free()
	_build()
	_title.text = title_text
	_fit_height.call_deferred()


func _fit_height() -> void:
	var vp := get_viewport_rect().size
	_scroll.custom_minimum_size.y = minf(content.get_combined_minimum_size().y, minf(max_height, vp.y - 140.0))


## 하위 클래스에서 구현
func _build() -> void:
	pass


# --- 도우미 ---

func label(text: String, variation: String = "", parent: Control = null) -> Label:
	var l := Label.new()
	l.text = text
	if variation != "":
		l.theme_type_variation = variation
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	(parent if parent != null else content).add_child(l)
	return l


func card(parent: Control = null) -> VBoxContainer:
	var c := PanelContainer.new()
	c.theme_type_variation = "Card"
	(parent if parent != null else content).add_child(c)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	c.add_child(box)
	return box


func button(text: String, callback: Callable, primary := true, parent: Control = null) -> Button:
	var b := Button.new()
	b.text = text
	if primary:
		b.theme_type_variation = "PrimaryButton"
	b.custom_minimum_size.y = UiTokens.TOUCH_MIN
	b.pressed.connect(callback)
	(parent if parent != null else content).add_child(b)
	return b


func row(left: String, right: String, right_variation: String = "", parent: Control = null) -> HBoxContainer:
	var h := HBoxContainer.new()
	(parent if parent != null else content).add_child(h)
	var l := Label.new()
	l.text = left
	l.theme_type_variation = "CaptionLabel"
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	var r := Label.new()
	r.text = right
	if right_variation != "":
		r.theme_type_variation = right_variation
	h.add_child(r)
	return h


## 커맨드 실행 + 실패 시 알림
static func run(cmd: Dictionary) -> bool:
	var r = GameService.execute(cmd)
	if not r.ok:
		EventBus.toast.emit(r.message(), "error")
	return r.ok
