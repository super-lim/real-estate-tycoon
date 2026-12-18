class_name GameHud
extends CanvasLayer
## 게임 HUD 루트: 상단 자산 바, 필지 패널, 알림, 일괄 수령 버튼, 부재 중 결과 팝업.

var top_bar: TopBar
var lot_panel: LotPanel
var toasts: ToastStack
var collect_all: CollectAllButton
var offline_popup: OfflinePopup
var quest_dock: QuestDock
var missions: MissionsPanel
var company: CompanyPanel
var confirm: ConfirmModal


func _ready() -> void:
	layer = 5
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = AppTheme.get_theme()
	add_child(root)
	lot_panel = LotPanel.new()
	root.add_child(lot_panel)
	# 상단 중앙 열: 자산 바 + 알림 (가운데 정렬은 컨테이너가 담당)
	var top := VBoxContainer.new()
	top.name = "TopColumn"
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_top = 16
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 10)
	root.add_child(top)
	top_bar = TopBar.new()
	top.add_child(top_bar)
	toasts = ToastStack.new()
	top.add_child(toasts)
	collect_all = CollectAllButton.new()
	collect_all.name = "CollectAll"
	root.add_child(collect_all)
	quest_dock = QuestDock.new()
	quest_dock.name = "QuestDock"
	root.add_child(quest_dock)
	# 모달·팝업은 마지막에 추가해 가장 위에 그린다
	missions = MissionsPanel.new()
	missions.name = "MissionsPanel"
	root.add_child(missions)
	company = CompanyPanel.new()
	company.name = "CompanyPanel"
	root.add_child(company)
	quest_dock.missions_pressed.connect(missions.open)
	quest_dock.company_pressed.connect(company.open)
	confirm = ConfirmModal.new()
	confirm.name = "ConfirmModal"
	root.add_child(confirm)
	lot_panel.confirm = confirm
	offline_popup = OfflinePopup.new()
	offline_popup.name = "OfflinePopup"
	root.add_child(offline_popup)
