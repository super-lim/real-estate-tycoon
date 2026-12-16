class_name City
extends Node3D
## 구역 하나의 3D 도시. 데이터(CityLayout)로부터 지면·도로·기존 건물·소품·필지를 생성하고
## 카메라·선택을 연결한다. 게임 상태는 바꾸지 않는다.

const OUTSKIRTS_MARGIN := 9
const PROP_MARGIN := 6
const CAMERA_MARGIN := 15.0
const LABEL_FONT := preload("res://assets/fonts/pretendard/Pretendard-SemiBold.otf")

@export var district_id := "old_town"

var data: GameData
var layout: CityLayout
var grid: CityGrid
var lots: Dictionary = {}  # lot_id -> LotNode
var rig: CameraRig
var selection: SelectionController
var environment_node: CityEnvironment

var _outskirts: MeshInstance3D
var _trees: MultiMeshInstance3D
var _lamps: MultiMeshInstance3D
var _hovered := ""
var _selected := ""
## 개발용 건물 미리보기: lot_id -> { type, level }
var _previews: Dictionary = {}


func _ready() -> void:
	add_to_group("city")
	data = DataRegistry.data
	layout = data.get_layout(district_id)
	if layout == null:
		push_error("City: unknown district %s" % district_id)
		return
	grid = CityGrid.new(layout, OUTSKIRTS_MARGIN)

	environment_node = CityEnvironment.new()
	environment_node.name = "Environment"
	add_child(environment_node)

	_add_mesh("Ground", CityMeshBuilder.build_ground(grid), false)
	_add_mesh("ExistingBuildings", CityMeshBuilder.build_fillers(grid, false), true)
	_outskirts = _add_mesh("Outskirts", CityMeshBuilder.build_fillers(grid, true), true)

	var props := PropScatter.scatter(grid, PROP_MARGIN)
	_trees = _add_multimesh("Trees", PropScatter.tree_mesh(), props.trees)
	_lamps = _add_multimesh("StreetLamps", PropScatter.lamp_mesh(), props.lamps)

	var lots_root := Node3D.new()
	lots_root.name = "Lots"
	add_child(lots_root)
	for entry in layout.lots:
		var lot := LotNode.new()
		lots_root.add_child(lot)
		var rect: Rect2i = entry.rect
		lot.setup(entry.id, entry.data, layout.rect_center_world(rect), layout.rect_size_world(rect), layout.lot_front(rect), LABEL_FONT)
		lots[entry.id] = lot

	rig = CameraRig.new()
	rig.name = "CameraRig"
	add_child(rig)
	var ws := layout.world_size()
	rig.set_bounds(Rect2(-ws.x * 0.5 - CAMERA_MARGIN, -ws.y * 0.5 - CAMERA_MARGIN, ws.x + CAMERA_MARGIN * 2, ws.y + CAMERA_MARGIN * 2))
	rig.snap()

	selection = SelectionController.new()
	selection.name = "Selection"
	selection.camera = rig.camera
	add_child(selection)

	EventBus.lot_hovered.connect(_on_lot_hovered)
	EventBus.lot_selected.connect(_on_lot_selected)
	EventBus.selection_cleared.connect(_on_selection_cleared)
	ViewSettings.quality_changed.connect(func(_p: String) -> void: apply_quality())
	apply_quality()


func apply_quality() -> void:
	var preset := ViewSettings.preset()
	environment_node.apply_quality(preset)
	var vp := get_viewport()
	var msaa := int(preset.get("msaa", 2))
	vp.msaa_3d = {0: Viewport.MSAA_DISABLED, 2: Viewport.MSAA_2X, 4: Viewport.MSAA_4X}.get(msaa, Viewport.MSAA_DISABLED)
	vp.scaling_3d_scale = float(preset.get("render_scale", 1.0))
	_outskirts.visible = bool(preset.get("outskirts", true))
	var density := clampf(float(preset.get("prop_density", 1.0)), 0.0, 1.0)
	var shadows := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(preset.get("prop_shadows", false)) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mmi in [_trees, _lamps]:
		mmi.multimesh.visible_instance_count = int(mmi.multimesh.instance_count * density)
		mmi.cast_shadow = shadows


## 개발용: 필지에 건물 외형을 미리 표시. 오류 메시지를 반환 ("" = 성공).
## 실제 건설은 3단계에서 GameService 커맨드로 구현된다.
func preview_building(lot_id: String, building_type: String, level: int) -> String:
	var lot: LotNode = lots.get(lot_id)
	if lot == null:
		return "알 수 없는 필지: %s" % lot_id
	if building_type == "":
		_previews.erase(lot_id)
		lot.clear_building()
		EventBus.dev_preview_changed.emit(lot_id, "", 0)
		return ""
	var allowed: Array = lot.lot_data.get("allowed_types", [])
	if not allowed.has(building_type):
		return "%s 에는 %s 을(를) 지을 수 없습니다" % [lot_id, data.get_building(building_type).get("name", building_type)]
	level = clampi(level, 1, int(lot.lot_data.get("max_level", 10)))
	var result := BuildingVisualBuilder.build(data.get_visual(building_type), data.visual_rules, level, lot.building_lot_size(), lot_id.hash())
	lot.show_building(result.mesh, result.height)
	_previews[lot_id] = {"type": building_type, "level": level}
	EventBus.dev_preview_changed.emit(lot_id, building_type, level)
	return ""


func get_preview(lot_id: String) -> Dictionary:
	return _previews.get(lot_id, {})


func _unhandled_key_input(event: InputEvent) -> void:
	if not OS.is_debug_build() or not event.pressed or event.echo or _selected == "":
		return
	var key: int = event.physical_keycode
	var current := get_preview(_selected)
	var msg := ""
	if key >= KEY_1 and key <= KEY_5:
		var idx := key - KEY_1
		if idx < data.building_order.size():
			msg = preview_building(_selected, data.building_order[idx], int(current.get("level", 1)))
	elif key == KEY_BRACKETRIGHT and not current.is_empty():
		msg = preview_building(_selected, current.type, current.level + 1)
	elif key == KEY_BRACKETLEFT and not current.is_empty():
		msg = preview_building(_selected, current.type, current.level - 1)
	elif key == KEY_0 or key == KEY_DELETE:
		msg = preview_building(_selected, "", 0)
	else:
		return
	get_viewport().set_input_as_handled()
	if msg != "":
		EventBus.dev_message.emit(msg)


func _on_lot_hovered(lot_id: String) -> void:
	if lots.has(_hovered):
		lots[_hovered].set_hovered(false)
	_hovered = lot_id
	if lots.has(_hovered):
		lots[_hovered].set_hovered(true)


func _on_lot_selected(lot_id: String) -> void:
	if lot_id == _selected:
		return
	if lots.has(_selected):
		lots[_selected].set_selected(false)
	_selected = lot_id
	if lots.has(_selected):
		lots[_selected].set_selected(true)


func _on_selection_cleared() -> void:
	_on_lot_selected("")


func _add_mesh(node_name: String, mesh: Mesh, cast_shadows: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _add_multimesh(node_name: String, mesh: Mesh, transforms: Array[Transform3D]) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = PropScatter.make_multimesh(mesh, transforms)
	add_child(mmi)
	return mmi
