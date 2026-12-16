class_name SelectionController
extends Node
## 클릭/탭으로 필지 선택, 마우스 호버. 드래그(카메라 이동)와 탭을 구분한다.
## 결과는 EventBus.lot_hovered / lot_selected / selection_cleared 로 알린다.

const TAP_MAX_MOVE := 10.0
const TAP_MAX_TIME := 0.5

var camera: Camera3D
var hovered_id := ""
var selected_id := ""

var _press_pos := Vector2.ZERO
var _press_time := 0
var _press_valid := false
var _touch_count := 0
var _pending_hover: Variant = null
var _pending_select: Variant = null


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_begin_press(event.position)
		else:
			_end_press(event.position)
	elif event is InputEventMouseMotion:
		_pending_hover = event.position
		if _press_valid and event.position.distance_to(_press_pos) > TAP_MAX_MOVE:
			_press_valid = false
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touch_count += 1
			if _touch_count == 1:
				_begin_press(event.position)
			else:
				_press_valid = false
		else:
			_touch_count = maxi(_touch_count - 1, 0)
			if _touch_count == 0:
				_end_press(event.position)
	elif event is InputEventScreenDrag:
		if event.position.distance_to(_press_pos) > TAP_MAX_MOVE:
			_press_valid = false
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		select("")


func _begin_press(pos: Vector2) -> void:
	_press_pos = pos
	_press_time = Time.get_ticks_msec()
	_press_valid = true


func _end_press(pos: Vector2) -> void:
	if _press_valid and pos.distance_to(_press_pos) <= TAP_MAX_MOVE and (Time.get_ticks_msec() - _press_time) <= TAP_MAX_TIME * 1000.0:
		_pending_select = pos
	_press_valid = false


func _physics_process(_delta: float) -> void:
	# 물리 공간 조회는 physics 단계에서만 수행
	if _pending_select != null:
		select(_raycast(_pending_select))
		_pending_select = null
	if _pending_hover != null:
		_set_hover(_raycast(_pending_hover))
		_pending_hover = null


func select(lot_id: String) -> void:
	if lot_id == selected_id:
		return
	selected_id = lot_id
	if lot_id == "":
		EventBus.selection_cleared.emit()
	else:
		EventBus.lot_selected.emit(lot_id)


func _set_hover(lot_id: String) -> void:
	if lot_id == hovered_id:
		return
	hovered_id = lot_id
	EventBus.lot_hovered.emit(lot_id)


func _raycast(screen_pos: Vector2) -> String:
	if camera == null:
		return ""
	var origin := camera.project_ray_origin(screen_pos)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + camera.project_ray_normal(screen_pos) * 3000.0, LotNode.COLLISION_LAYER)
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or hit.collider == null:
		return ""
	return str(hit.collider.get_meta("lot_id", ""))
