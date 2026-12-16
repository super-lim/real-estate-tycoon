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
var _flag: MeshInstance3D
var _build_root: Node3D
var _building: MeshInstance3D
var _scaffold: MeshInstance3D
var _crane: Node3D
var _crane_jib: Node3D
var _label: Label3D
var _owned := false
var _confetti: CPUParticles3D
var _height := 0.0
var _upgrading := false
var _bubble: Label3D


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

	_flag = MeshInstance3D.new()
	_flag.mesh = _flag_mesh()
	_flag.position = _sign.position
	_flag.rotation.y = _sign.rotation.y
	_flag.visible = false
	add_child(_flag)

	# 건물·비계·크레인은 정면 방향으로 회전된 루트 아래에 둔다 (로컬 +Z = 정면)
	_build_root = Node3D.new()
	_build_root.name = "BuildRoot"
	_build_root.position.y = TOP_Y
	_build_root.rotation.y = atan2(front.x, front.z)
	add_child(_build_root)
	_building = MeshInstance3D.new()
	_building.name = "Building"
	_build_root.add_child(_building)
	_scaffold = MeshInstance3D.new()
	_scaffold.name = "Scaffold"
	_scaffold.visible = false
	_build_root.add_child(_scaffold)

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

	# 미수령 임대료 말풍선 (건물 위, 항상 카메라를 향함)
	_bubble = Label3D.new()
	_bubble.name = "RentBubble"
	_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble.no_depth_test = true
	_bubble.fixed_size = true
	_bubble.pixel_size = 0.0007
	_bubble.font_size = 36
	_bubble.outline_size = 14
	_bubble.modulate = Color("#F6C760")
	_bubble.outline_modulate = Color("#2A1D05")
	_bubble.render_priority = 1
	if font:
		_bubble.font = font
	_bubble.visible = false
	add_child(_bubble)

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


## 소유 여부 표시: 미소유 = 판매 표지판, 소유(빈 땅) = 회사 깃발
func set_owned(owned: bool) -> void:
	_owned = owned
	_refresh_markers()


func _refresh_markers() -> void:
	var empty := _building.mesh == null
	_sign.visible = not _owned and empty
	_flag.visible = _owned and empty


## 건물 크기를 필지 로컬(정면 = +Z) 기준으로 변환: 정면이 ±X 면 가로·세로가 바뀐다.
func building_lot_size() -> Vector2:
	var inner := size_m - Vector2(MARGIN, MARGIN) * 2.0
	return inner if absf(front.z) > 0.5 else Vector2(inner.y, inner.x)


func show_building(mesh: Mesh, height: float) -> void:
	_building.mesh = mesh
	_building.scale = Vector3.ONE
	_height = height
	_upgrading = false
	_scaffold.visible = false
	_remove_crane()
	_refresh_markers()
	_set_collision_height(maxf(height, 2.0))
	_label.position.y = maxf(height, 4.0) + 6.0
	_bubble.position.y = maxf(height, 2.0) + 2.5
	if mesh == null:
		_bubble.visible = false


func clear_building() -> void:
	show_building(null, 0.0)


## 공사 중 표시: 비계 + 타워크레인, 건물은 진행률에 따라 솟아오른다.
func show_construction(mesh: Mesh, height: float) -> void:
	show_building(mesh, height)
	var aabb := mesh.get_aabb()
	_scaffold.mesh = _scaffold_mesh(aabb)
	_scaffold.visible = true
	_crane = _make_crane(aabb)
	_build_root.add_child(_crane)
	set_construction_progress(0.0)


## 업그레이드 중 표시: 현재 건물은 그대로 두고 비계 + 크레인만 세운다.
func show_upgrade(mesh: Mesh, height: float) -> void:
	show_construction(mesh, height)
	_building.scale = Vector3.ONE
	_upgrading = true


func set_construction_progress(p: float) -> void:
	if not _upgrading:
		_building.scale = Vector3(1.0, lerpf(0.05, 1.0, clampf(p, 0.0, 1.0)), 1.0)
	if _crane_jib:
		_crane_jib.rotation.y = sin(Time.get_ticks_msec() / 2600.0) * 0.9


## 준공·업그레이드 완료 연출: 비계 제거, 건물이 새 높이로 솟아오르며 완성, 축하 파티클.
## 업그레이드면 이전 높이에서 시작한다.
func play_completion(mesh: Mesh, height: float) -> void:
	var start_scale := 0.05
	if _building.mesh != null:
		start_scale = _building.scale.y * (_height / height if height > 0.0 else 1.0)
	show_building(mesh, height)
	_building.scale = Vector3(1.0, start_scale, 1.0)
	var tw := create_tween()
	tw.tween_property(_building, "scale", Vector3.ONE, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _confetti == null:
		_confetti = _make_confetti()
		add_child(_confetti)
	_confetti.position.y = height + 2.0
	_confetti.restart()


func is_under_construction() -> bool:
	return _scaffold.visible


func is_upgrading() -> bool:
	return _scaffold.visible and _upgrading


## 미수령 임대료 말풍선. text 가 비면 숨김. full = 보관 한도 도달 (붉은 강조)
func set_rent_bubble(text: String, full: bool) -> void:
	# 선택·호버 중에는 이름표와 겹치므로 숨긴다 (패널에 금액이 표시됨)
	_bubble.visible = text != "" and _building.mesh != null and not (_hovered or _selected)
	if not _bubble.visible:
		return
	_bubble.text = text
	_bubble.modulate = Color("#FF8A65") if full else Color("#F6C760")


func rent_bubble_text() -> String:
	return _bubble.text if _bubble.visible else ""


func _remove_crane() -> void:
	if _crane != null:
		_crane.queue_free()
		_crane = null
		_crane_jib = null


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


static func _flag_mesh() -> ArrayMesh:
	var st := MeshKit.begin()
	MeshKit.box(st, Vector3(0, TOP_Y, 0), Vector3(0.12, 3.4, 0.12), MeshKit.hex("#D9DEE5"))
	MeshKit.box(st, Vector3(0.7, TOP_Y + 2.4, 0), Vector3(1.3, 0.9, 0.06), MeshKit.hex("#3E7BFA"))
	MeshKit.box(st, Vector3(0.7, TOP_Y + 2.4, 0.04), Vector3(0.5, 0.3, 0.02), MeshKit.hex("#E8B04B"))
	return MeshKit.commit(st)


## 비계: 외곽 기둥 + 3m 간격 수평재
static func _scaffold_mesh(aabb: AABB) -> ArrayMesh:
	var st := MeshKit.begin()
	var color := MeshKit.hex("#C98B2E")
	var pad := 0.8
	var x0 := aabb.position.x - pad
	var x1 := aabb.end.x + pad
	var z0 := aabb.position.z - pad
	var z1 := aabb.end.z + pad
	var h := aabb.end.y + 1.5
	var t := 0.14
	var poles: Array[Vector3] = []
	for edge in [[Vector3(x0, 0, z0), Vector3(x1, 0, z0)], [Vector3(x1, 0, z0), Vector3(x1, 0, z1)], [Vector3(x1, 0, z1), Vector3(x0, 0, z1)], [Vector3(x0, 0, z1), Vector3(x0, 0, z0)]]:
		var a: Vector3 = edge[0]
		var b: Vector3 = edge[1]
		var n := maxi(1, int(a.distance_to(b) / 4.0))
		for i in n:
			poles.append(a.lerp(b, float(i) / n))
	for p in poles:
		MeshKit.box(st, p, Vector3(t, h, t), color)
	var y := 3.0
	while y < h:
		MeshKit.box(st, Vector3((x0 + x1) * 0.5, y, z0), Vector3(x1 - x0, t, t), color)
		MeshKit.box(st, Vector3((x0 + x1) * 0.5, y, z1), Vector3(x1 - x0, t, t), color)
		MeshKit.box(st, Vector3(x0, y, (z0 + z1) * 0.5), Vector3(t, t, z1 - z0), color)
		MeshKit.box(st, Vector3(x1, y, (z0 + z1) * 0.5), Vector3(t, t, z1 - z0), color)
		y += 3.0
	return MeshKit.commit(st)


func _make_crane(aabb: AABB) -> Node3D:
	var root := Node3D.new()
	root.name = "Crane"
	var h := aabb.end.y + 10.0
	var yellow := MeshKit.hex("#E8B04B")
	var dark := MeshKit.hex("#3A3F47")
	var base := Vector3(aabb.position.x - 2.5, 0, aabb.position.z - 2.5)
	var st := MeshKit.begin()
	MeshKit.box(st, base, Vector3(1.2, h, 1.2), yellow)
	MeshKit.box(st, base, Vector3(3.0, 0.8, 3.0), dark)
	var mast := MeshInstance3D.new()
	mast.mesh = MeshKit.commit(st)
	root.add_child(mast)
	_crane_jib = Node3D.new()
	_crane_jib.position = base + Vector3(0, h, 0)
	root.add_child(_crane_jib)
	var reach := maxf(aabb.size.x, aabb.size.z) * 1.1 + 4.0
	var jst := MeshKit.begin()
	MeshKit.box(jst, Vector3(reach * 0.5, 0, 0), Vector3(reach, 0.9, 0.9), yellow)
	MeshKit.box(jst, Vector3(-3.5, 0, 0), Vector3(7.0, 0.9, 0.9), yellow)
	MeshKit.box(jst, Vector3(-6.0, -1.0, 0), Vector3(2.0, 1.8, 1.6), dark)
	MeshKit.box(jst, Vector3(0.8, -1.6, 0.9), Vector3(1.6, 1.6, 1.4), MeshKit.hex("#DDE3EA", MeshKit.GLASS_DIM))
	MeshKit.box(jst, Vector3(reach * 0.7, -6.0, 0), Vector3(0.08, 6.0, 0.08), dark)
	var jib := MeshInstance3D.new()
	jib.mesh = MeshKit.commit(jst)
	_crane_jib.add_child(jib)
	return root


static func _make_confetti() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = 48
	p.lifetime = 1.8
	p.explosiveness = 0.95
	var m := BoxMesh.new()
	m.size = Vector3(0.6, 0.6, 0.08)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.material = mat
	p.mesh = m
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 10.0
	p.initial_velocity_max = 18.0
	p.gravity = Vector3(0, -14, 0)
	p.angular_velocity_min = -360.0
	p.angular_velocity_max = 360.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color("#E8B04B"))
	ramp.set_color(1, Color("#3E7BFA"))
	ramp.add_point(0.5, Color("#2FBF71"))
	p.color_initial_ramp = ramp
	return p


static func _sign_mesh() -> ArrayMesh:
	var st := MeshKit.begin()
	var post := MeshKit.hex("#5A626C")
	MeshKit.box(st, Vector3(-0.8, TOP_Y, 0), Vector3(0.12, 2.2, 0.12), post)
	MeshKit.box(st, Vector3(0.8, TOP_Y, 0), Vector3(0.12, 2.2, 0.12), post)
	MeshKit.box(st, Vector3(0, TOP_Y + 1.2, 0), Vector3(2.2, 1.1, 0.12), MeshKit.hex("#3E7BFA"))
	MeshKit.box(st, Vector3(0, TOP_Y + 1.55, 0.07), Vector3(1.6, 0.18, 0.02), MeshKit.hex("#F2F5FA"))
	MeshKit.box(st, Vector3(0, TOP_Y + 1.3, 0.07), Vector3(1.2, 0.12, 0.02), MeshKit.hex("#E8B04B"))
	return MeshKit.commit(st)
