extends SceneTree
## 통합 테스트: 메인 씬에 실제 입력 이벤트(마우스·터치·키)를 주입해 카메라·선택·UI 차단을 검증한다.
## 실행: godot --headless --path . -s tests/integration/input_test.gd

var city  # 타입 미지정: -s 스크립트 컴파일 시점에는 오토로드가 없어 City 를 참조할 수 없음
var failures := PackedStringArray()
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var main: Node = load("res://src/main/Main.tscn").instantiate()
	root.add_child(main)
	await _frames(5)
	city = get_first_node_in_group("city")
	_check(city != null, "city exists")
	var rig = city.rig

	# 1) 클릭으로 필지 선택
	var p10 := _screen_of("OLD-10")
	await _click(p10)
	_check(city._selected == "OLD-10", "click selects OLD-10 (got '%s')" % city._selected)

	# 2) 드래그 = 카메라 이동, 선택 변화 없음, 잡은 땅이 커서를 따라옴
	var start := Vector2(640, 400)
	var grabbed: Vector3 = rig._ground_point(start)
	var t0: Vector3 = rig.target
	await _drag(start, start + Vector2(220, 60))
	await _frames(3)
	_check(rig.target.distance_to(t0) > 5.0, "drag pans camera")
	_check(city._selected == "OLD-10", "drag does not change selection")
	var now: Vector3 = rig._ground_point(start + Vector2(220, 60))
	_check(now.distance_to(grabbed) < 1.5, "grabbed ground follows cursor (off by %.2fm)" % now.distance_to(grabbed))

	# 3) 휠 줌
	var d0: float = rig.distance
	_mouse_button(MOUSE_BUTTON_WHEEL_UP, true, Vector2(640, 360))
	await _frames(2)
	_check(rig.distance < d0, "wheel up zooms in")

	# 4) 경계 밖으로 못 나감
	for i in 30:
		await _drag(Vector2(200, 360), Vector2(1100, 360))
	_check(rig.bounds.has_point(Vector2(rig.target.x, rig.target.z)) or _on_edge(rig), "camera target clamped to bounds")
	rig.target = Vector3.ZERO
	rig.distance = 170
	rig.snap()
	await _frames(2)

	# 5) 터치 탭으로 선택
	var p5 := _screen_of("OLD-05")
	await _tap(p5)
	_check(city._selected == "OLD-05", "touch tap selects OLD-05 (got '%s')" % city._selected)

	# 6) 두 손가락 핀치 아웃 = 확대, 선택 유지
	var d1: float = rig.distance
	_touch(0, true, Vector2(600, 360))
	_touch(1, true, Vector2(680, 360))
	for i in 10:
		_touch_drag(1, Vector2(680 + (i + 1) * 15, 360))
	_touch(1, false, Vector2(830, 360))
	_touch(0, false, Vector2(600, 360))
	await _frames(3)
	_check(rig.distance < d1, "pinch out zooms in (%.1f -> %.1f)" % [d1, rig.distance])
	_check(city._selected == "OLD-05", "pinch does not change selection")

	# 7) UI 버튼 클릭은 3D 로 전달되지 않음
	var before_quality: String = _vs().quality
	var btn: Button = _find_button(main, "그래픽 품질")
	_check(btn != null, "quality button exists")
	if btn:
		await _click(btn.get_global_rect().get_center())
		_check(_vs().quality != before_quality, "quality button cycles preset")
		_check(city._selected == "OLD-05", "clicking UI does not select/deselect lots")

	# 8) 개발용 미리보기 키
	await _key(KEY_3)
	_check(city.lots["OLD-05"].has_building(), "key 3 previews officetel on OLD-05")
	await _key(KEY_BRACKETRIGHT)
	_check(int(city.get_preview("OLD-05").get("level", 0)) == 2, "] raises preview level")
	await _key(KEY_5)
	_check(city.get_preview("OLD-05").get("type", "") == "officetel", "office not allowed on OLD-05 (unchanged)")

	# 9) 빈 곳 클릭 = 선택 해제, Esc = 선택 해제
	await _click(_screen_of_world(Vector3(-75, 0, -50)))  # 교차로
	_check(city._selected == "", "click on road clears selection")
	await _click(p5)
	await _key(KEY_ESCAPE)
	_check(city._selected == "", "Esc clears selection")

	# 10) 시간대 전환 키
	var tod: String = _vs().time_of_day
	await _key(KEY_T)
	_check(_vs().time_of_day != tod, "T cycles time of day")

	print("\ninput integration: %d checks, %d failed" % [checks, failures.size()])
	for f in failures:
		printerr("  FAIL ", f)
	quit(1 if failures.size() > 0 else 0)


func _check(cond: bool, label: String) -> void:
	checks += 1
	if cond:
		print("  PASS ", label)
	else:
		failures.append(label)


func _on_edge(rig) -> bool:
	var r: Rect2 = rig.bounds.grow(0.01)
	return r.has_point(Vector2(rig.target.x, rig.target.z))


func _screen_of(lot_id: String) -> Vector2:
	return _screen_of_world(city.lots[lot_id].global_position + Vector3(0, 0.4, 0))


func _screen_of_world(p: Vector3) -> Vector2:
	return city.rig.camera.unproject_position(p)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame


func _mouse_button(button: MouseButton, pressed: bool, pos: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	root.push_input(e, true)


func _mouse_move(from: Vector2, to: Vector2, held: bool) -> void:
	var e := InputEventMouseMotion.new()
	e.position = to
	e.global_position = to
	e.relative = to - from
	if held:
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e, true)


func _click(pos: Vector2) -> void:
	_mouse_move(pos, pos, false)
	_mouse_button(MOUSE_BUTTON_LEFT, true, pos)
	_mouse_button(MOUSE_BUTTON_LEFT, false, pos)
	await _frames(3)


func _drag(from: Vector2, to: Vector2) -> void:
	_mouse_button(MOUSE_BUTTON_LEFT, true, from)
	var steps := 8
	var prev := from
	for i in steps:
		var p := from.lerp(to, float(i + 1) / steps)
		_mouse_move(prev, p, true)
		prev = p
	_mouse_button(MOUSE_BUTTON_LEFT, false, to)
	await _frames(1)


func _touch(index: int, pressed: bool, pos: Vector2) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.pressed = pressed
	e.position = pos
	root.push_input(e, true)


func _touch_drag(index: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	root.push_input(e, true)


func _tap(pos: Vector2) -> void:
	_touch(0, true, pos)
	_touch(0, false, pos)
	await _frames(3)


func _key(keycode: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = keycode
	e.physical_keycode = keycode
	e.pressed = true
	root.push_input(e, true)
	var r := e.duplicate()
	r.pressed = false
	root.push_input(r, true)
	await _frames(2)


func _find_button(node: Node, prefix: String) -> Button:
	if node is Button and (node as Button).text.begins_with(prefix):
		return node
	for c in node.get_children():
		var b := _find_button(c, prefix)
		if b:
			return b
	return null


## -s 스크립트는 오토로드 등록 전에 컴파일되므로 이름 대신 노드로 접근
func _vs() -> Node:
	return root.get_node("ViewSettings")
