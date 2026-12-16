class_name CameraRig
extends Node3D
## 타이쿤용 궤도 카메라. 이동(Pan)·회전·줌, 경계 제한, 부드러운 보간.
## 마우스·키보드·터치(한 손가락 이동, 두 손가락 핀치/회전)·트랙패드 제스처 지원.
## 터치에서 에뮬레이션된 마우스 이벤트는 무시한다 (이중 처리 방지).

@export var min_distance := 35.0
@export var max_distance := 300.0
@export var min_pitch := 35.0  # 도(수평 기준). 너무 낮으면 카메라가 건물 사이로 파고든다
@export var max_pitch := 75.0
@export var smoothing := 12.0
@export var key_pan_speed := 1.1  # 거리 대비 초당 이동 비율
@export var key_rotate_speed := 90.0  # 도/초
@export var drag_threshold := 8.0  # 픽셀

var target := Vector3.ZERO
var yaw := 35.0
var pitch := 52.0
var distance := 170.0
var bounds := Rect2(-100, -100, 200, 200)

var camera: Camera3D

var _cur_target := Vector3.ZERO
var _cur_yaw := 35.0
var _cur_pitch := 52.0
var _cur_distance := 170.0
var _mouse_mode := 0  # 0 없음, 1 이동, 2 회전
var _mouse_press_pos := Vector2.ZERO
var _mouse_dragging := false
var _touches: Dictionary = {}  # index -> Vector2
var _touch_dragging := false


func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = 45.0
	camera.near = 0.5
	camera.far = 2500.0
	add_child(camera)
	snap()


func set_bounds(rect: Rect2) -> void:
	bounds = rect
	target = _clamp_target(target)


## 보간 없이 즉시 목표 상태로 이동
func snap() -> void:
	_cur_target = target
	_cur_yaw = yaw
	_cur_pitch = pitch
	_cur_distance = distance
	_apply()


func focus_on(point: Vector3) -> void:
	target = _clamp_target(Vector3(point.x, 0, point.z))


func zoom_t() -> float:
	return inverse_lerp(min_distance, max_distance, distance)


func is_dragging() -> bool:
	return _mouse_dragging or _touch_dragging


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseButton:
		_on_mouse_button(event)
	elif event is InputEventMouseMotion:
		_on_mouse_motion(event)
	elif event is InputEventScreenTouch:
		_on_touch(event)
	elif event is InputEventScreenDrag:
		_on_drag(event)
	elif event is InputEventMagnifyGesture:
		_zoom(1.0 / event.factor, event.position)
	elif event is InputEventPanGesture:
		_pan_screen(event.position, event.position - event.delta * 8.0)


func _on_mouse_button(e: InputEventMouseButton) -> void:
	match e.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			if e.pressed:
				_zoom(0.88, e.position)
		MOUSE_BUTTON_WHEEL_DOWN:
			if e.pressed:
				_zoom(1.0 / 0.88, e.position)
		MOUSE_BUTTON_LEFT:
			_set_mouse_mode(1, e)
		MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
			_set_mouse_mode(2, e)


func _set_mouse_mode(mode: int, e: InputEventMouseButton) -> void:
	if e.pressed:
		_mouse_mode = mode
		_mouse_press_pos = e.position
		_mouse_dragging = false
	elif _mouse_mode == mode:
		_mouse_mode = 0
		_mouse_dragging = false


func _on_mouse_motion(e: InputEventMouseMotion) -> void:
	if _mouse_mode == 0:
		return
	if not _mouse_dragging:
		if e.position.distance_to(_mouse_press_pos) < drag_threshold:
			return
		_mouse_dragging = true
	if _mouse_mode == 1:
		_pan_screen(e.position - e.relative, e.position)
	else:
		yaw -= e.relative.x * 0.3
		pitch = clampf(pitch + e.relative.y * 0.2, min_pitch, max_pitch)


func _on_touch(e: InputEventScreenTouch) -> void:
	if e.pressed:
		_touches[e.index] = e.position
		if _touches.size() == 1:
			_touch_dragging = false
			_mouse_press_pos = e.position
	else:
		_touches.erase(e.index)
		if _touches.is_empty():
			_touch_dragging = false


func _on_drag(e: InputEventScreenDrag) -> void:
	if not _touches.has(e.index):
		_touches[e.index] = e.position
	var prev: Vector2 = _touches[e.index]
	if _touches.size() == 1:
		if not _touch_dragging and e.position.distance_to(_mouse_press_pos) < drag_threshold:
			_touches[e.index] = e.position
			return
		_touch_dragging = true
		_pan_screen(prev, e.position)
	elif _touches.size() >= 2:
		_touch_dragging = true
		var other_idx: int = -1
		for k in _touches:
			if k != e.index:
				other_idx = k
				break
		var other: Vector2 = _touches[other_idx]
		var d0 := prev.distance_to(other)
		var d1 := e.position.distance_to(other)
		if d0 > 1.0 and d1 > 1.0:
			var mid := (e.position + other) * 0.5
			_zoom(d0 / d1, mid)
		var a0 := (prev - other).angle()
		var a1 := (e.position - other).angle()
		yaw += rad_to_deg(wrapf(a1 - a0, -PI, PI))
		_pan_screen((prev + other) * 0.5, (e.position + other) * 0.5)
	_touches[e.index] = e.position


## factor < 1 = 확대. 화면 좌표 쪽으로 다가가며 줌.
func _zoom(factor: float, screen_pos: Vector2) -> void:
	var new_distance := clampf(distance * factor, min_distance, max_distance)
	var applied := new_distance / distance
	var p: Variant = _ground_point(screen_pos)
	if p != null:
		target = _clamp_target(target.lerp(p, 1.0 - applied))
	distance = new_distance


## 화면의 from 지점에 있던 땅이 to 지점으로 따라오도록 이동 ("잡아 끌기").
func _pan_screen(from: Vector2, to: Vector2) -> void:
	var a: Variant = _ground_point(from)
	var b: Variant = _ground_point(to)
	if a == null or b == null:
		return
	var delta: Vector3 = a - b
	var new_target := _clamp_target(target + delta)
	_cur_target += new_target - target
	target = new_target


func _ground_point(screen_pos: Vector2) -> Variant:
	if camera == null:
		return null
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	if dir.y > -0.001:
		return null
	var t := -origin.y / dir.y
	return origin + dir * t


func _clamp_target(p: Vector3) -> Vector3:
	return Vector3(clampf(p.x, bounds.position.x, bounds.end.x), 0.0, clampf(p.z, bounds.position.y, bounds.end.y))


func _process(delta: float) -> void:
	_keyboard(delta)
	var k := 1.0 - exp(-smoothing * delta)
	_cur_target = _cur_target.lerp(target, k)
	_cur_yaw = lerpf(_cur_yaw, yaw, k)
	_cur_pitch = lerpf(_cur_pitch, pitch, k)
	_cur_distance = lerpf(_cur_distance, distance, k)
	_apply()


func _keyboard(delta: float) -> void:
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	var move := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		move.y -= 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		move.y += 1
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		move.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		move.x += 1
	if move != Vector2.ZERO:
		var r := deg_to_rad(yaw)
		var fwd := Vector3(-sin(r), 0, -cos(r))
		var right := Vector3(cos(r), 0, -sin(r))
		target = _clamp_target(target + (right * move.x + fwd * move.y).normalized() * distance * key_pan_speed * delta)
	if Input.is_physical_key_pressed(KEY_Q):
		yaw += key_rotate_speed * delta
	if Input.is_physical_key_pressed(KEY_E):
		yaw -= key_rotate_speed * delta
	if Input.is_physical_key_pressed(KEY_EQUAL) or Input.is_physical_key_pressed(KEY_KP_ADD):
		distance = clampf(distance * (1.0 - 1.5 * delta), min_distance, max_distance)
	if Input.is_physical_key_pressed(KEY_MINUS) or Input.is_physical_key_pressed(KEY_KP_SUBTRACT):
		distance = clampf(distance * (1.0 + 1.5 * delta), min_distance, max_distance)


func _apply() -> void:
	if camera == null:
		return
	# 가까울수록 시점을 약간 낮춰 입체감을 준다
	var zt := inverse_lerp(min_distance, max_distance, _cur_distance)
	var p := deg_to_rad(clampf(_cur_pitch - (1.0 - zt) * 8.0, 25.0, 85.0))
	var y := deg_to_rad(_cur_yaw)
	var offset := Vector3(sin(y) * cos(p), sin(p), cos(y) * cos(p)) * _cur_distance
	camera.global_position = _cur_target + offset
	camera.look_at(_cur_target, Vector3.UP)
