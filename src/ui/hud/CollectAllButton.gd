class_name CollectAllButton
extends Button
## 화면 하단 중앙: 모든 건물의 미수령 임대료를 한 번에 받는 버튼.
## 받을 돈이 없으면 숨긴다 (작동하지 않는 버튼을 보여주지 않음).
## 임대료는 매초 쌓이므로, 수령 직후 버튼이 바로 다시 나타나지 않도록 1분치 이상 모였을 때만 표시한다.

const REFRESH_SEC := 0.25
const MIN_MINUTES := 1.0

var _timer := 0.0


func _ready() -> void:
	theme_type_variation = "PrimaryButton"
	custom_minimum_size = Vector2(260, UiTokens.TOUCH_MIN + 8)
	add_theme_font_size_override("font_size", 18)
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_top -= 56
	offset_bottom -= 56
	pressed.connect(_on_pressed)
	EventBus.state_changed.connect(refresh)
	refresh()


func refresh() -> void:
	var total: int = GameService.uncollected()
	var threshold := maxi(1, int(GameService.net_per_hour() * MIN_MINUTES / 60.0))
	visible = total >= threshold
	if visible:
		text = "임대료 모두 받기  ₩%s" % Format.money_short(total)


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = REFRESH_SEC
		refresh()


func _on_pressed() -> void:
	var r = GameService.execute({"type": "collect_all"})
	if not r.ok:
		EventBus.toast.emit(r.message(), "error")
	refresh()
