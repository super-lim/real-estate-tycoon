class_name TopBar
extends PanelContainer
## 상단 자산 바: 회사 등급 · 현금 · 총자산 · 시간당 순수익 · 건설 슬롯.
## 총자산에는 계속 쌓이는 미수령 임대료가 포함되므로 1초마다 갱신한다.

const REFRESH_SEC := 1.0

var _grade: Label
var _cash: Label
var _assets: Label
var _income: Label
var _jobs: Label
var _grade_next: Label
var _timer := 0.0


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 28)
	add_child(row)
	_grade = _stat(row, "회사 등급", "StatValue")
	_grade_next = Label.new()
	_grade_next.theme_type_variation = "CaptionLabel"
	_grade.get_parent().add_child(_grade_next)
	_cash = _stat(row, "현금", "MoneyLabel")
	_assets = _stat(row, "총자산", "StatValue")
	_income = _stat(row, "순수익", "PositiveLabel")
	_jobs = _stat(row, "건설 슬롯", "StatValue")
	EventBus.state_changed.connect(refresh)
	refresh()


func _stat(parent: Control, caption: String, variation: String) -> Label:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	parent.add_child(box)
	var c := Label.new()
	c.text = caption
	c.theme_type_variation = "CaptionLabel"
	box.add_child(c)
	var v := Label.new()
	v.theme_type_variation = variation
	box.add_child(v)
	return v


func refresh() -> void:
	var s: PlayerState = GameService.state
	var d: GameData = DataRegistry.data
	_grade.text = str(Progression.grade_info(d, s.company_grade).get("name", ""))
	var nxt := Progression.next_grade(d, s.company_grade)
	_grade_next.text = "다음 등급 %d%%" % floori(Progression.next_grade_progress(s, d) * 100.0) if not nxt.is_empty() else "최고 등급"
	_cash.text = "₩ " + Format.thousands(s.cash)
	_assets.text = "₩ " + Format.money_short(GameService.total_assets())
	_income.text = "₩ %s / 시간" % Format.money_short(GameService.net_per_hour())
	_jobs.text = "%d / %d" % [s.active_jobs(), Progression.max_jobs(s, d)]


func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = REFRESH_SEC
		refresh()
