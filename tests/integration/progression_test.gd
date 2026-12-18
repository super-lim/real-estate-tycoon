extends SceneTree
## 통합 테스트 (5단계): 튜토리얼 보상, 미션·출석 창, 내 회사 → 필지 이동, 매각·재건축 확인 창.
## 실행: godot --headless --path . -s tests/integration/progression_test.gd -- --save-slot=test_progression

var city
var hud
var failures := PackedStringArray()
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main: Node = load("res://src/main/Main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	var gs := root.get_node("GameService")
	gs.new_game()
	await _frames(2)
	city = get_first_node_in_group("city")
	hud = root.find_child("GameHud", true, false)

	# 1) 튜토리얼: 첫 퀘스트 표시 → 달성 → 보상 받기
	_check(_find_label(hud, "첫 토지 매입") != null, "tutorial card shows first quest")
	_check(_find_button(hud, "보상 받기") == null, "no claim button before goal")
	gs.execute({"type": "buy_lot", "lot_id": "OLD-02"})
	await _frames(2)
	var claim := _find_button(hud.quest_dock, "보상 받기")
	_check(claim != null, "claim button after buying a lot")
	var cash: int = gs.state.cash
	if claim:
		await _click(claim)
	_check(gs.state.tutorial_index == 1 and gs.state.cash == cash + 2000, "tutorial reward ₩2,000 received")
	_check(_find_label(hud, "첫 건물 착공") != null, "next quest shown")

	# 2) 미션·출석 창
	await _click(_find_button(hud.quest_dock, "미션 · 출석"))
	_check(hud.missions.visible, "missions panel opens")
	_check(_find_label(hud.missions, "일일 미션") != null, "daily missions listed")
	cash = gs.state.cash
	var att := _find_button(hud.missions, "오늘 출석 보상 받기")
	if att:
		await _click(att)
	_check(gs.state.cash > cash and not Quests.can_claim_attendance(gs.state, gs.data(), root.get_node("GameClock").now()), "attendance claimed via panel")
	await _frames(2)
	_check(_find_label(hud.missions, "오늘 출석 완료") != null, "panel refreshed after claim")
	await _click(_find_button(hud.missions, "닫기"))
	_check(not hud.missions.visible, "missions panel closes")

	# 3) 등급 2 전에는 매각 잠김 안내
	gs.execute({"type": "start_construction", "lot_id": "OLD-02", "building_type": "small_shop"})
	gs.dev_advance(31)
	await _frames(2)
	root.get_node("EventBus").select_lot_requested.emit("OLD-02")
	await _frames(3)
	_check(_find_label(hud.lot_panel, "부터 매각과 재건축") != null, "sell/rebuild locked before grade 2")
	_check(_find_button(hud.lot_panel, "매각하기") == null, "no sell button before grade 2")

	# 4) 등급 2 → 내 회사 → 보기 → 매각 확인 창
	gs.dev_set_cash(300000)
	await _frames(2)
	_check(gs.state.company_grade == 2, "grade 2 reached")
	await _click(_find_button(hud.quest_dock, "내 회사"))
	_check(hud.company.visible and _find_label(hud.company, "회사 등급 2") != null, "company panel shows grade 2")
	var view := _find_button(hud.company, "보기")
	if view:
		await _click(view)
	await _frames(3)
	_check(not hud.company.visible and hud.lot_panel.visible and hud.lot_panel.lot_id == "OLD-02", "'보기' selects the lot")
	var sell := _find_button(hud.lot_panel, "매각하기")
	_check(sell != null and not sell.disabled, "sell button enabled at grade 2")
	if sell:
		await _click(sell)
	_check(hud.confirm.visible, "sell asks for confirmation")
	await _click(_find_button(hud.confirm, "취소"))
	_check(gs.state.owns("OLD-02") and not hud.confirm.visible, "cancel keeps the lot")
	await _click(_find_button(hud.lot_panel, "매각하기"))
	cash = gs.state.cash
	var expect: int = CommandProcessor.sale_price(gs.state, gs.data(), "OLD-02")
	await _click(_find_button(hud.confirm, "매각하기"))
	await _frames(3)
	_check(not gs.state.owns("OLD-02") and gs.state.cash >= cash + expect, "lot sold for ≥ ₩%d" % expect)
	_check(not city.lots["OLD-02"].has_building(), "building removed from city")

	# 5) 재건축: 소형 상가 → 다가구 주택
	gs.execute({"type": "buy_lot", "lot_id": "OLD-03"})
	gs.execute({"type": "start_construction", "lot_id": "OLD-03", "building_type": "small_shop"})
	gs.dev_advance(31)
	root.get_node("EventBus").select_lot_requested.emit("OLD-03")
	await _frames(3)
	var rb := _find_button(hud.lot_panel, "재건축")
	_check(rb != null and not rb.disabled, "rebuild option available")
	if rb:
		await _click(rb)
	_check(hud.confirm.visible and _find_label(hud.confirm, "철거되어 사라집니다") != null, "rebuild confirmation warns about demolition")
	await _click(_find_button(hud.confirm, "재건축하기"))
	await _frames(3)
	var b = gs.state.get_lot("OLD-03").building
	_check(b.building_type == "multi_family" and b.is_constructing(), "rebuilt as multi_family under construction")
	_check(city.lots["OLD-03"].is_under_construction(), "scaffold shown for rebuild")

	# 6) 저장 후 다시 불러와도 진행 유지
	gs.state = PlayerState.new_game(gs.data(), 0)
	_check(gs.reload_from_disk(), "reload")
	_check(gs.state.tutorial_index == 1 and int(gs.state.stats.get("buildings_rebuilt", 0)) == 1 and int(gs.state.attendance.count) == 1, "quest, rebuild and attendance progress persisted")

	root.get_node("SaveService").delete_save()
	print("\nprogression integration: %d checks, %d failed" % [checks, failures.size()])
	for x in failures:
		printerr("  FAIL ", x)
	quit(1 if failures.size() > 0 else 0)


func _check(cond: bool, label: String) -> void:
	checks += 1
	if cond:
		print("  PASS ", label)
	else:
		failures.append(label)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _click(target) -> void:
	if target == null:
		return
	var pos: Vector2 = target.get_global_rect().get_center() if target is Control else target
	var m := InputEventMouseMotion.new()
	m.position = pos
	m.global_position = pos
	root.push_input(m, true)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = pos
		e.global_position = pos
		root.push_input(e, true)
	await _frames(3)


func _find_buttons(node: Node, prefix: String) -> Array[Button]:
	var out: Array[Button] = []
	if node is Button and node.is_visible_in_tree() and (node as Button).text.begins_with(prefix):
		out.append(node)
	for c in node.get_children():
		out.append_array(_find_buttons(c, prefix))
	return out


func _find_button(node: Node, prefix: String) -> Button:
	var all := _find_buttons(node, prefix)
	return all[0] if all.size() > 0 else null


func _find_label(node: Node, text: String) -> Label:
	if node is Label and node.is_visible_in_tree() and (node as Label).text.contains(text):
		return node
	for c in node.get_children():
		var l := _find_label(c, text)
		if l:
			return l
	return null
