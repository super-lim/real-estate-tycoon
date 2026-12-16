class_name MeshKit
extends RefCounted
## SurfaceTool 기반 로우폴리 프리미티브 생성기 (플랫 셰이딩, 정점 색).
## 색은 sRGB Color 로 받고 내부에서 선형으로 변환한다. alpha 는 유리/발광 마스크 (CityMaterials 참고).

const GLASS_LIT := 0.0  # 밤에 완전히 켜진 창
const GLASS_DIM := 0.55
const GLASS_DARK := 0.88
const SOLID := 1.0


static func begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func commit(st: SurfaceTool) -> ArrayMesh:
	var mesh := st.commit()
	if mesh != null and mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, CityMaterials.body())
	return mesh


static func hex(value: String, alpha: float = SOLID) -> Color:
	var c := Color.html(value)
	c.a = alpha
	return c


## 삼각형 하나. outward 방향을 바라보는 면이 앞면이 되도록 정렬한다.
static func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color, outward: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	if n.dot(outward) < 0.0:
		var tmp := b
		b = c
		c = tmp
		n = -n
	n = n.normalized()
	var lin := color.srgb_to_linear()
	lin.a = color.a
	st.set_color(lin)
	st.set_normal(n)
	# Godot는 시계 방향(앞에서 볼 때)을 앞면으로 취급하므로 a, c, b 순서로 넣는다.
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(b)


static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, outward: Vector3) -> void:
	tri(st, a, b, c, color, outward)
	tri(st, a, c, d, color, outward)


## 박스. base = 바닥면 중심, size = (가로, 높이, 세로). bottom=false 면 바닥면 생략.
static func box(st: SurfaceTool, base: Vector3, size: Vector3, color: Color, bottom: bool = false, top_color: Variant = null) -> void:
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var y0 := base.y
	var y1 := base.y + size.y
	var x0 := base.x - hx
	var x1 := base.x + hx
	var z0 := base.z - hz
	var z1 := base.z + hz
	var tc: Color = color if top_color == null else top_color
	quad(st, Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), tc, Vector3.UP)
	if bottom:
		quad(st, Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1), color, Vector3.DOWN)
	quad(st, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), color, Vector3.BACK)
	quad(st, Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), color, Vector3.FORWARD)
	quad(st, Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), color, Vector3.RIGHT)
	quad(st, Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), color, Vector3.LEFT)


## 박공지붕. base = 지붕 바닥 중심, size = (가로, 높이, 세로). 용마루는 긴 축 방향.
static func gable(st: SurfaceTool, base: Vector3, size: Vector3, color: Color, gable_color: Color) -> void:
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var y0 := base.y
	var y1 := base.y + size.y
	var x0 := base.x - hx
	var x1 := base.x + hx
	var z0 := base.z - hz
	var z1 := base.z + hz
	if size.x >= size.z:
		var r0 := Vector3(x0, y1, base.z)
		var r1 := Vector3(x1, y1, base.z)
		quad(st, Vector3(x0, y0, z1), Vector3(x1, y0, z1), r1, r0, color, Vector3(0, 1, 1))
		quad(st, Vector3(x0, y0, z0), Vector3(x1, y0, z0), r1, r0, color, Vector3(0, 1, -1))
		tri(st, Vector3(x0, y0, z0), Vector3(x0, y0, z1), r0, gable_color, Vector3.LEFT)
		tri(st, Vector3(x1, y0, z0), Vector3(x1, y0, z1), r1, gable_color, Vector3.RIGHT)
	else:
		var r0 := Vector3(base.x, y1, z0)
		var r1 := Vector3(base.x, y1, z1)
		quad(st, Vector3(x1, y0, z0), Vector3(x1, y0, z1), r1, r0, color, Vector3(1, 1, 0))
		quad(st, Vector3(x0, y0, z0), Vector3(x0, y0, z1), r1, r0, color, Vector3(-1, 1, 0))
		tri(st, Vector3(x0, y0, z0), Vector3(x1, y0, z0), r0, gable_color, Vector3.FORWARD)
		tri(st, Vector3(x0, y0, z1), Vector3(x1, y0, z1), r1, gable_color, Vector3.BACK)


## 원뿔 (나무 수관 등). base = 바닥 중심.
static func cone(st: SurfaceTool, base: Vector3, radius: float, height: float, segments: int, color: Color) -> void:
	var tip := base + Vector3(0, height, 0)
	for i in segments:
		var a0 := TAU * i / segments
		var a1 := TAU * (i + 1) / segments
		var p0 := base + Vector3(cos(a0) * radius, 0, sin(a0) * radius)
		var p1 := base + Vector3(cos(a1) * radius, 0, sin(a1) * radius)
		var mid := (p0 + p1) * 0.5 - base
		tri(st, p0, p1, tip, color, mid + Vector3(0, radius * radius / height, 0))
		tri(st, p0, p1, base, color, Vector3.DOWN)


## 수평 사각형 (도로 표시 등). center 기준, 위를 바라봄.
static func flat_rect(st: SurfaceTool, center: Vector3, size: Vector2, color: Color) -> void:
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	quad(st, center + Vector3(-hx, 0, -hz), center + Vector3(hx, 0, -hz), center + Vector3(hx, 0, hz), center + Vector3(-hx, 0, hz), color, Vector3.UP)
