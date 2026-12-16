extends SceneTree
## 통합 테스트: 실제 UI 버튼으로 매입 → 건설 → 준공 → 저장 → 재시작(불러오기) 흐름 검증.
## 4단계: 부재 중 결과 팝업 → 일괄 수령, 패널에서 임대료 받기·업그레이드, 말풍선, 하단 일괄 수령 버튼.
## 실행: godot --headless --path . -s tests/integration/gameplay_test.gd -- --save-slot=test_gameplay

var city
var failures := PackedStringArray()
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main: Node = load("res://src/main/Main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	var gs := root.get_node("GameService")
	var save := root.get_node("SaveService")
	gs.new_game()
	await _frames(2)
	city = get_first_node_in_group("city")
	_check(gs.state.cash == 30000, "new game starts with ₩30,000")
	_check(str(save.slot).begins_with("test_"), "uses test save slot (%s)" % save.slot)

	# 1) 필지 클릭 → 패널에 매입 버튼
	await _click(_screen_of("OLD-02"))
	var buy := _find_button(root, "매입하기")
	_check(buy != null and not buy.disabled, "buy button enabled for OLD-02")
	await _click(buy.get_global_rect().get_center())
	_check(gs.state.owns("OLD-02"), "OLD-02 purchased via UI")
	_check(gs.state.cash == 30000 - 3900, "cash deducted (%d)" % gs.state.cash)
	_check(city.lots["OLD-02"]._flag.visible, "owned flag shown on lot")

	# 2) 건물 카드: 허용된 2종만, 첫 카드 = 소형 상가
	var builds := _find_buttons(root, "건설 시작")
	_check(builds.size() == 2, "two build options on small lot (got %d)" % builds.size())
	await _click(builds[0].get_global_rect().get_center())
	var b = gs.state.get_lot("OLD-02").building
	_check(b != null and b.building_type == "small_shop" and b.is_busy(), "small shop under construction")
	_check(gs.state.cash == 30000 - 3900 - 6000, "construction cost deducted")
	await _frames(2)
	_check(city.lots["OLD-02"].is_under_construction(), "scaffold visible")
	_check(_find_label(root, "공사 중") != null, "panel shows construction progress")

	# 3) 돈이 부족한 필지는 버튼 비활성 + 사유 표시
	await _click(_screen_of("OLD-10"))
	var buy10 := _find_button(root, "매입하기")
	_check(buy10 != null and buy10.disabled, "OLD-10 buy disabled (not enough cash)")
	_check(_find_label(root, "현금이 ₩49,900 부족합니다") != null, "shows shortage reason")

	# 4) 시간 경과 → 준공
	gs.dev_advance(31)
	await _frames(3)
	b = gs.state.get_lot("OLD-02").building
	_check(not b.is_busy(), "construction completed after 31s")
	_check(not city.lots["OLD-02"].is_under_construction(), "scaffold removed after completion")
	_check(city.lots["OLD-02"].has_building(), "building visible after completion")

	# 5) 저장 파일 확인
	var text := FileAccess.get_file_as_string(save.path())
	var decoded: Dictionary = SaveCodec.decode(text)
	_check(decoded.ok, "save file decodes")
	_check(decoded.ok and decoded.state.get_lot("OLD-02").building.status == "operating", "save file has operating building")

	# 6) 재시작 시뮬레이션: 메모리 상태를 버리고 디스크에서 복원
	gs.state = PlayerState.new_game(gs.data(), 0)
	_check(gs.reload_from_disk(), "reload from disk")
	_check(gs.state.owns("OLD-02") and gs.state.cash == 20100, "state restored (cash %d)" % gs.state.cash)
	await _frames(2)
	_check(city.lots["OLD-02"].has_building(), "city shows restored building")

	# 7) 건설 중 저장 → 오프라인 경과 후 불러오면 준공
	gs.execute({"type": "start_construction", "lot_id": "OLD-01", "building_type": "multi_family"}) # 미보유 → 실패
	gs.execute({"type": "buy_lot", "lot_id": "OLD-01"})
	var r = gs.execute({"type": "start_construction", "lot_id": "OLD-01", "building_type": "multi_family"})
	_check(r.ok, "start multi_family on OLD-01")
	root.get_node("GameClock").dev_advance(3600)  # 앱이 꺼져 있던 1시간
	_check(gs.reload_from_disk(), "reload after offline hour")
	var mf = gs.state.get_lot("OLD-01").building
	_check(not mf.is_busy() and mf.rent_buffer > 0, "completed offline and earned rent (%d)" % mf.rent_buffer)

	# 7-2) 부재 중 결과 팝업 → 모두 받기
	await _frames(3)
	var rep: Dictionary = gs.offline_report
	_check(_find_label(root, "다시 오신 것을 환영합니다") != null, "offline popup shown")
	_check(not rep.is_empty() and int(rep.completed) == 1, "report counts offline completion")
	_check(not rep.is_empty() and int(rep.rent_gained) > 0, "report shows rent gained (%s)" % str(rep.get("rent_gained")))
	var cash_before: int = gs.state.cash
	var collectable: int = gs.uncollected()
	var take := _find_button(root, "모두 받기")
	_check(take != null, "popup has collect-all button")
	if take:
		await _click(take.get_global_rect().get_center())
	# 클릭 사이에도 실제 시간이 흘러 몇 원 더 쌓일 수 있다 → 이상(>=)으로 비교
	_check(gs.state.cash >= cash_before + collectable and gs.uncollected() <= 2, "popup collect adds ≥ ₩%d to cash" % collectable)
	_check(_find_label(root, "다시 오신 것을 환영합니다") == null, "popup closed after collecting")

	# 7-3) 운영 중 건물: 10분 뒤 패널에서 임대료 받기
	gs.dev_advance(600)
	await _frames(3)
	city.update_rent_bubbles()
	_check(city.lots["OLD-02"].rent_bubble_text().begins_with("₩"), "rent bubble above shop (%s)" % city.lots["OLD-02"].rent_bubble_text())
	await _click(_screen_of("OLD-02"))
	var shop = gs.state.get_lot("OLD-02").building
	var buf: int = shop.rent_buffer
	var collect := _find_button(root, "임대료 받기")
	_check(collect != null and not collect.disabled and buf > 0, "collect button enabled (buffer %d)" % buf)
	cash_before = gs.state.cash
	if collect:
		await _click(collect.get_global_rect().get_center())
	_check(gs.state.cash >= cash_before + buf and shop.rent_buffer <= 1, "collected shop rent via panel")

	# 7-4) 업그레이드 → 비계 → 완료 후 Lv.2
	var up := _find_button(root, "업그레이드")
	_check(up != null and not up.disabled, "upgrade button enabled")
	cash_before = gs.state.cash
	if up:
		await _click(up.get_global_rect().get_center())
	_check(shop.is_upgrading() and gs.state.cash == cash_before - 2100, "upgrade started, ₩2,100 paid")
	await _frames(2)
	_check(city.lots["OLD-02"].is_upgrading(), "scaffold shown during upgrade")
	_check(_find_label(root, "Lv.2 업그레이드 중") != null, "panel shows upgrade progress")
	gs.dev_advance(16)
	await _frames(3)
	_check(shop.level == 2 and not shop.is_busy(), "upgrade completed to Lv.2")
	_check(not city.lots["OLD-02"].is_under_construction(), "scaffold removed after upgrade")
	_check(_find_label(root, "소형 상가  Lv.2") != null, "panel shows Lv.2")

	# 7-5) 상단 바 순수익, 하단 일괄 수령 버튼
	_check(_find_label(root, "/ 시간") != null, "top bar shows net income per hour")
	gs.dev_advance(600)
	await _frames(3)
	var all_btn := _find_button(root, "임대료 모두 받기")
	_check(all_btn != null, "collect-all button visible when rent is waiting")
	if all_btn:
		await _click(all_btn.get_global_rect().get_center())
	_check(gs.uncollected() <= 2, "collect-all empties every buffer")
	await _frames(2)
	_check(_find_button(root, "임대료 모두 받기") == null, "collect-all hidden when nothing to collect")

	# 8) 백업 복구: 본 파일 손상 시 .bak 사용
	var f := FileAccess.open(save.path(), FileAccess.WRITE)
	f.store_string("{broken")
	f.close()
	_check(gs.reload_from_disk(), "recovers from .bak when main save is corrupted")

	save.delete_save()
	print("\ngameplay integration: %d checks, %d failed" % [checks, failures.size()])
	for x in failures:
		printerr("  FAIL ", x)
	quit(1 if failures.size() > 0 else 0)


func _check(cond: bool, label: String) -> void:
	checks += 1
	if cond:
		print("  PASS ", label)
	else:
		failures.append(label)


func _screen_of(lot_id: String) -> Vector2:
	return city.rig.camera.unproject_position(city.lots[lot_id].global_position + Vector3(0, 0.4, 0))


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _click(pos: Vector2) -> void:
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


func _find_label(node: Node, prefix: String) -> Label:
	if node is Label and node.is_visible_in_tree() and (node as Label).text.contains(prefix):
		return node
	for c in node.get_children():
		var l := _find_label(c, prefix)
		if l:
			return l
	return null
