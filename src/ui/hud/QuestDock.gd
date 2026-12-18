class_name QuestDock
extends VBoxContainer
## 왼쪽 아래: 현재 튜토리얼 퀘스트 카드 + [미션·출석] [내 회사] 버튼.
## "다음에 무엇을 할지"를 항상 보여주는 것이 목적 (5단계 완료 기준).

const REFRESH_SEC := 1.0
const WIDTH := 300

signal missions_pressed
signal company_pressed

var _card: PanelContainer
var _count: Label
var _title: Label
var _desc: Label
var _bar: ProgressBar
var _progress: Label
var _hint: Label
var _claim: Button
var _missions_btn: Button
var _timer := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	offset_left = 16
	offset_bottom = -64
	custom_minimum_size.x = WIDTH
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 8)
	_card = PanelContainer.new()
	add_child(_card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	_card.add_child(box)
	_count = _label(box, "CaptionLabel")
	_title = _label(box, "StatValue")
	_desc = _label(box, "")
	_bar = ProgressBar.new()
	_bar.custom_minimum_size.y = 8
	_bar.show_percentage = false
	box.add_child(_bar)
	_progress = _label(box, "CaptionLabel")
	_hint = _label(box, "CaptionLabel")
	_claim = Button.new()
	_claim.theme_type_variation = "PrimaryButton"
	_claim.custom_minimum_size.y = UiTokens.TOUCH_MIN
	_claim.pressed.connect(_on_claim)
	box.add_child(_claim)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	add_child(buttons)
	_missions_btn = _dock_button(buttons, "미션 · 출석", func() -> void: missions_pressed.emit())
	_dock_button(buttons, "내 회사", func() -> void: company_pressed.emit())
	EventBus.state_changed.connect(refresh)
	refresh()


func _label(parent: Control, variation: String) -> Label:
	var l := Label.new()
	if variation != "":
		l.theme_type_variation = variation
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDTH - 32
	parent.add_child(l)
	return l


func _dock_button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2((WIDTH - 8) / 2.0, UiTokens.TOUCH_MIN)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func refresh() -> void:
	var s: PlayerState = GameService.state
	var d: GameData = DataRegistry.data
	var q := Quests.current_tutorial(s, d)
	_card.visible = not q.is_empty()
	var n := Quests.claimable_count(s, d, GameClock.now())
	_missions_btn.text = "미션 · 출석" + ("  (%d)" % n if n > 0 else "")
	if q.is_empty():
		return
	_count.text = "튜토리얼 %d / %d" % [s.tutorial_index + 1, d.tutorial().size()]
	_title.text = str(q.title)
	_desc.text = str(q.desc)
	var p := Quests.progress(s, d, q.condition)
	_bar.max_value = maxi(p[1], 1)
	_bar.value = mini(p[0], p[1])
	var money := (q.condition as Dictionary).has("total_assets") or (q.condition as Dictionary).has("net_per_hour") or str(q.condition.get("stat", "")) == "rent_collected"
	_progress.text = ("₩%s / ₩%s" % [Format.money_short(mini(p[0], p[1])), Format.money_short(p[1])]) if money else "%d / %d" % [mini(p[0], p[1]), p[1]]
	_hint.text = str(q.get("hint", ""))
	_hint.visible = _hint.text != ""
	var done := p[0] >= p[1]
	_claim.visible = done
	_claim.text = "보상 받기  ₩%s" % Format.thousands(int(q.reward.cash))


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = REFRESH_SEC
		refresh()


func _on_claim() -> void:
	var q := Quests.current_tutorial(GameService.state, DataRegistry.data)
	if not q.is_empty():
		ModalPanel.run({"type": "claim_quest", "quest_id": str(q.id)})
