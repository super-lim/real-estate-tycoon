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
var _visual_keys: Dictionary = {}  # lot_id -> 마지막으로 그린 상태 키
var _ready_done := false
var _bubble_timer := 0.0
## 말풍선은 이 시간(분)만큼의 순임대가 쌓였을 때부터 표시 (1초마다 깜빡이며 생기지 않도록)
const BUBBLE_MIN_MINUTES := 1.0
const BUBBLE_REFRESH_SEC := 0.5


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
	EventBus.select_lot_requested.connect(_on_select_requested)
	ViewSettings.quality_changed.connect(func(_p: String) -> void: apply_quality())
	EventBus.state_changed.connect(sync_from_state)
	apply_quality()
	sync_from_state()
	_ready_done = true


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


## 게임 상태 → 필지 비주얼 동기화. 비주얼 키가 바뀐 필지만 메시를 다시 만든다.
func sync_from_state() -> void:
	for id in lots:
		_sync_lot(id)


func _sync_lot(lot_id: String) -> void:
	var lot: LotNode = lots[lot_id]
	var ls: LotState = GameService.state.get_lot(lot_id)
	var key := "none"
	if ls != null:
		key = "owned"
		if ls.building != null:
			# c = 신축 공사 중, u = 업그레이드 중, o = 운영 중
			var tag := "c" if ls.building.is_constructing() else ("u" if ls.building.is_upgrading() else "o")
			key = "%s:%s:%d" % [tag, ls.building.building_type, ls.building.level]
	var prev: String = _visual_keys.get(lot_id, "")
	if key == prev:
		return
	_visual_keys[lot_id] = key
	lot.set_owned(ls != null)
	if ls == null or ls.building == null:
		lot.clear_building()
		return
	var b := ls.building
	var result := BuildingVisualBuilder.build(data.get_visual(b.building_type), data.visual_rules, b.level, lot.building_lot_size(), lot_id.hash())
	if b.is_constructing():
		lot.show_construction(result.mesh, result.height)
	elif b.is_upgrading():
		lot.show_upgrade(result.mesh, result.height)
	elif (prev.begins_with("c:") or prev.begins_with("u:")) and _ready_done:
		lot.play_completion(result.mesh, result.height)
	else:
		lot.show_building(result.mesh, result.height)


func _process(delta: float) -> void:
	_bubble_timer -= delta
	if _bubble_timer <= 0.0:
		_bubble_timer = BUBBLE_REFRESH_SEC
		update_rent_bubbles()
	var now := GameClock.now_precise()
	for id in lots:
		var lot: LotNode = lots[id]
		if not lot.is_under_construction():
			continue
		var ls: LotState = GameService.state.get_lot(id)
		if ls == null or ls.building == null:
			continue
		var b := ls.building
		var total := maxf(float(b.job_ends_at - b.job_started_at), 1.0)
		lot.set_construction_progress((now - b.job_started_at) / total)


## 미수령 임대료 말풍선 갱신
func update_rent_bubbles() -> void:
	for id in lots:
		var lot: LotNode = lots[id]
		var ls: LotState = GameService.state.get_lot(id)
		var b: BuildingState = ls.building if ls != null else null
		if b == null or not Settlement.earns_rent(b):
			lot.set_rent_bubble("", false)
			continue
		var lot_dict := data.get_lot(id)
		var rate := Settlement.rate_milli_per_hour(data, lot_dict, b)
		var threshold := maxi(1, int(rate * BUBBLE_MIN_MINUTES / 60.0 / 1000.0))
		if b.rent_buffer < threshold:
			lot.set_rent_bubble("", false)
			continue
		var full := b.rent_buffer >= Settlement.buffer_cap(data, lot_dict, b)
		lot.set_rent_bubble(("₩%s 가득" if full else "₩%s") % Format.money_short(b.rent_buffer), full)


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


func _on_select_requested(lot_id: String) -> void:
	if not lots.has(lot_id):
		return
	selection.select(lot_id)
	rig.focus_on(lots[lot_id].global_position)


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
