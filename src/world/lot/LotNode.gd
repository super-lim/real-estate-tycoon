class_name LotNode
extends Node3D
## 필지 하나의 3D 표현: 부지, 판매 표지판, 하이라이트, 건물 슬롯, 선택용 충돌체.
## 상태를 직접 바꾸지 않는다 — City 가 데이터/이벤트에 따라 set_* 를 호출한다.

const COLLISION_LAYER := 1 << 1  # 레이어 2: 필지
const BASE_Y := CityMeshBuilder.SIDEWALK_H
const SLAB_H := 0.2
const TOP_Y := BASE_Y + SLAB_H
const MARGIN := 0.6
const HOVER_COLOR := Color(1, 1, 1, 0.85)
const SELECT_COLOR := Color("#3E7BFA")

var lot_id: String = ""
var lot_data: Dictionary = {}
var size_m: Vector2 = Vector2.ONE
var front: Vector3 = Vector3.BACK

var _hovered := false
var _selected := false
var _time := 0.0
var _shape: BoxShape3D
var _shape_node: CollisionShape3D
var _frame: MeshInstance3D
var _fill: MeshInstance3D
var _sign: MeshInstance3D
var _building: MeshInstance3D
var _label: Label3D


func setup(id: String, data: Dictionary, center: Vector3, size: Vector2, front_dir: Vector3, font: Font = null) -> void:
	lot_id = id
	lot_data = data
	size_m = size
	front = front_dir
	name = "Lot_" + id
	position = center
	var inner := size - Vector2(MARGIN, MARGIN) * 2.0

	var ground := MeshInstance3D.new()
	var st := MeshKit.begin()
	MeshKit.box(st, Vector3(0, BASE_Y, 0), Vector3(inner.x, SLAB_H, inner.y), MeshKit.hex("#8C8275"), false, MeshKit.hex("#A39783"))
	ground.mesh = MeshKit.commit(st)
	ground.name = "Ground"
	add_child(ground)

	_fill = MeshInstance3D.new()
	var fill_mesh := PlaneMesh.new()
	fill_mesh.size = inner
	_fill.mesh = fill_mesh
	_fill.position.y = TOP_Y + 0.03
	_fill.material_override = CityMaterials.flat(Color(SELECT_COLOR, 0.28))
	_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fill.visible = false
	add_child(_fill)

	_frame = MeshInstance3D.new()
	_frame.mesh = _frame_mesh(inner, 0.35)
	_frame.position.y = TOP_Y
	_frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_frame.visible = false
	add_child(_frame)

	_sign = MeshInstance3D.new()
	_sign.mesh = _sign_mesh()
	# 정면 왼쪽 모서리 근처
	var tangent := Vector3(-front.z, 0, front.x)
	var half_along_front := (inner.x if absf(front.z) > 0.5 else inner.y) * 0.5
	var half_depth := (inner.y if absf(front.z) > 0.5 else inner.x) * 0.5
	_sign.position = front * (half_depth - 1.2) + tangent * (half_along_front - 1.5)
	_sign.rotation.y = atan2(front.x, front.z)
	add_child(_sign)

	_building = MeshInstance3D.new()
	_building.name = "Building"
	_building.position.y = TOP_Y
	_building.rotation.y = atan2(front.x, front.z)
	add_child(_building)

	_label = Label3D.new()
	_label.text = id
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.fixed_size = true
	_label.pixel_size = 0.0008
	_label.font_size = 40
	_label.outline_size = 12
	_label.modulate = Color.WHITE
	_label.outline_modulate = Color("#0F1B2D")
	if font:
		_label.font = font
	_label.position.y = 6.0
	_label.visible = false
	add_child(_label)

	var body := StaticBody3D.new()
	body.collision_layer = COLLISION_LAYER
	body.collision_mask = 0
	body.set_meta("lot_id", id)
	_shape = BoxShape3D.new()
	_shape_node = CollisionShape3D.new()
	_shape_node.shape = _shape
	body.add_child(_shape_node)
	add_child(body)
	_set_collision_height(2.0)
	set_process(false)


## 건물 크기를 필지 로컬(정면 = +Z) 기준으로 변환: 정면이 ±X 면 가로·세로가 바뀐다.
func building_lot_size() -> Vector2:
	var inner := size_m - Vector2(MARGIN, MARGIN) * 2.0
	return inner if absf(front.z) > 0.5 else Vector2(inner.y, inner.x)


func show_building(mesh: Mesh, height: float) -> void:
	_building.mesh = mesh
	_sign.visible = mesh == null
	_set_collision_height(maxf(height, 2.0))
	_label.position.y = maxf(height, 4.0) + 4.0


func clear_building() -> void:
	show_building(null, 0.0)


func has_building() -> bool:
	return _building.mesh != null


func set_hovered(value: bool) -> void:
	_hovered = value
	_refresh()


func set_selected(value: bool) -> void:
	_selected = value
	_refresh()


func _refresh() -> void:
	_frame.visible = _hovered or _selected
	_fill.visible = _selected
	_label.visible = _hovered or _selected
	_frame.material_override = CityMaterials.flat(SELECT_COLOR if _selected else HOVER_COLOR)
	set_process(_selected)
	if not _selected:
		_frame.scale = Vector3.ONE


func _process(delta: float) -> void:
	_time += delta
	var pulse := 1.0 + 0.012 * sin(_time * 5.0)
	_frame.scale = Vector3(pulse, 1.0, pulse)


func _set_collision_height(h: float) -> void:
	_shape.size = Vector3(size_m.x - MARGIN, h, size_m.y - MARGIN)
	_shape_node.position.y = h * 0.5


static func _frame_mesh(inner: Vector2, t: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx := inner.x * 0.5
	var hz := inner.y * 0.5
	var h := 0.12
	for b in [
		[Vector3(0, 0, hz - t * 0.5), Vector3(inner.x, h, t)],
		[Vector3(0, 0, -hz + t * 0.5), Vector3(inner.x, h, t)],
		[Vector3(hx - t * 0.5, 0, 0), Vector3(t, h, inner.y - 2 * t)],
		[Vector3(-hx + t * 0.5, 0, 0), Vector3(t, h, inner.y - 2 * t)],
	]:
		MeshKit.box(st, b[0], b[1], Color.WHITE)
	return st.commit()


static func _sign_mesh() -> ArrayMesh:
	var st := MeshKit.begin()
	var post := MeshKit.hex("#5A626C")
	MeshKit.box(st, Vector3(-0.8, TOP_Y, 0), Vector3(0.12, 2.2, 0.12), post)
	MeshKit.box(st, Vector3(0.8, TOP_Y, 0), Vector3(0.12, 2.2, 0.12), post)
	MeshKit.box(st, Vector3(0, TOP_Y + 1.2, 0), Vector3(2.2, 1.1, 0.12), MeshKit.hex("#3E7BFA"))
	MeshKit.box(st, Vector3(0, TOP_Y + 1.55, 0.07), Vector3(1.6, 0.18, 0.02), MeshKit.hex("#F2F5FA"))
	MeshKit.box(st, Vector3(0, TOP_Y + 1.3, 0.07), Vector3(1.2, 0.12, 0.02), MeshKit.hex("#E8B04B"))
	return MeshKit.commit(st)
