class_name ToastStack
extends VBoxContainer
## 화면 상단 중앙의 짧은 알림 목록. EventBus.toast 와 게임 이벤트를 문장으로 표시한다.
## (부재 중 결과는 OfflinePopup 이 표시)

const DURATION := 3.0
const MAX_TOASTS := 4
const KIND_COLORS := {"info": UiTokens.TEXT_PRIMARY, "success": UiTokens.POSITIVE, "error": UiTokens.NEGATIVE}


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	alignment = BoxContainer.ALIGNMENT_BEGIN
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 6)
	EventBus.toast.connect(show_toast)
	EventBus.game_event.connect(_on_game_event)


func show_toast(text: String, kind: String = "info") -> void:
	while get_child_count() >= MAX_TOASTS:
		var old := get_child(0)
		remove_child(old)
		old.queue_free()
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", KIND_COLORS.get(kind, UiTokens.TEXT_PRIMARY))
	panel.add_child(l)
	add_child(panel)
	var tw := panel.create_tween()
	tw.tween_interval(DURATION)
	tw.tween_property(panel, "modulate:a", 0.0, 0.4)
	tw.tween_callback(panel.queue_free)


static func describe(e: Dictionary, data: GameData) -> Array:
	var bname := str(data.get_building(str(e.get("building_type", ""))).get("name", ""))
	match str(e.get("type", "")):
		"lot_purchased":
			return ["필지 %s 매입 완료 (₩%s)" % [e.lot_id, Format.thousands(int(e.price))], "success"]
		"construction_started":
			return ["%s 착공 — %s" % [bname, e.lot_id], "info"]
		"construction_completed":
			return ["%s 준공! (%s)" % [bname, e.lot_id], "success"]
		"upgrade_started":
			return ["%s Lv.%d 업그레이드 시작 — %s" % [bname, int(e.level), e.lot_id], "info"]
		"upgrade_completed":
			return ["%s Lv.%d 업그레이드 완료! (%s)" % [bname, int(e.level), e.lot_id], "success"]
		"rent_collected":
			return ["임대료 +₩%s (%s)" % [Format.thousands(int(e.amount)), e.lot_id], "success"]
		"rent_collected_all":
			return ["임대료 +₩%s (건물 %d채)" % [Format.thousands(int(e.amount)), int(e.count)], "success"]
		"lot_sold":
			return ["필지 %s 매각 완료 +₩%s" % [e.lot_id, Format.thousands(int(e.price))], "success"]
		"building_rebuilt":
			return ["%s 철거 → %s 재건축 착공 (%s)" % [str(data.get_building(str(e.old_type)).get("name", "")), bname, e.lot_id], "info"]
		"quest_claimed":
			return ["퀘스트 완료: %s +₩%s" % [e.title, Format.thousands(int(e.reward))], "success"]
		"daily_claimed":
			return ["미션 완료: %s +₩%s" % [e.title, Format.thousands(int(e.reward))], "success"]
		"daily_bonus_claimed":
			return ["일일 미션 모두 완료! +₩%s" % Format.thousands(int(e.reward)), "success"]
		"attendance_claimed":
			return ["출석 %d일차 보상 +₩%s" % [int(e.day), Format.thousands(int(e.reward))], "success"]
		"daily_refreshed":
			return ["새 일일 미션이 도착했습니다", "info"]
		"grade_up":
			var gi := Progression.grade_info(data, int(e.grade))
			var perks := Progression.perk_text(gi)
			return ["회사 등급 상승: %s%s" % [gi.get("name", ""), (" — " + perks + " 해금") if perks != "" else ""], "success"]
	return []


func _on_game_event(e: Dictionary) -> void:
	var t := describe(e, DataRegistry.data)
	if not t.is_empty():
		show_toast(t[0], t[1])

