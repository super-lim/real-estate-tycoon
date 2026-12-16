class_name BuildingVisualBuilder
extends RefCounted
## 건물 종류(spec) + 레벨 → 로우폴리 메시 생성.
## 레벨별 외형 규칙(GAME_DESIGN_DOCUMENT.md §7.2)은 data/balance/building_visuals.json 의 rules 를 따른다.
## 로컬 좌표: 원점 = 필지 중심 지면, +Z = 정면(도로 쪽).
## 반환: { "mesh": ArrayMesh, "height": float }

const GLASS_COLOR := "#2F4A63"
const CURTAIN_GLASS := "#4F7EA6"
const ROOF_COLOR := "#7D838B"
const GABLE_ROOF_COLOR := "#4F3A33"
const EQUIP_COLOR := "#A9B0B8"
const GREEN_COLOR := "#4E9A57"
const LIGHT_COLOR := "#FFE2A8"
const MIN_FOOTPRINT := 4.0


static func build(spec: Dictionary, rules: Dictionary, level: int, lot_size: Vector2, seed_value: int = 0) -> Dictionary:
	var floors_table: Array = spec.get("floors", [1])
	level = clampi(level, 1, floors_table.size())
	var ctx := _Context.new()
	ctx.spec = spec
	ctx.rules = rules
	ctx.level = level
	ctx.rng.seed = hash([seed_value, level, str(spec.get("facade_base", ""))])
	ctx.st = MeshKit.begin()
	ctx.facade = MeshKit.hex(spec.get("facade_premium" if level >= int(rules.get("premium_facade_level", 4)) else "facade_base", "#CCCCCC"))
	ctx.ground = MeshKit.hex(spec.get("ground_color", "#555555"))
	ctx.accent = MeshKit.hex(spec.get("accent", "#3E7BFA"))
	ctx.fh = float(spec.get("floor_height", 3.2))
	ctx.gfh = float(spec.get("ground_floor_height", ctx.fh))

	var floors := int(floors_table[level - 1])
	var ratio := float(spec.get("footprint_ratio", 0.75))
	var fp := Vector2(maxf(lot_size.x * ratio, MIN_FOOTPRINT), maxf(lot_size.y * ratio, MIN_FOOTPRINT))
	var towers := int(spec.get("towers", 1))
	var height := 0.0
	if towers >= 2:
		# 긴 축을 따라 두 동으로 분할, 두 번째 동은 약간 낮게
		var along_x := fp.x >= fp.y
		var length := fp.x if along_x else fp.y
		var gap := length * 0.2
		var each := (length - gap) * 0.5
		var offset := (each + gap) * 0.5
		var size := Vector2(each, fp.y) if along_x else Vector2(fp.x, each)
		var o := Vector3(offset, 0, 0) if along_x else Vector3(0, 0, offset)
		height = _tower(ctx, -o, size, floors, true)
		_tower(ctx, o, size, maxi(1, roundi(floors * 0.85)), false)
	else:
		height = _tower(ctx, Vector3.ZERO, fp, floors, true)
	return {"mesh": MeshKit.commit(ctx.st), "height": height}


class _Context:
	var spec: Dictionary
	var rules: Dictionary
	var level: int
	var rng := RandomNumberGenerator.new()
	var st: SurfaceTool
	var facade: Color
	var ground: Color
	var accent: Color
	var fh: float
	var gfh: float

	func reached(rule_key: String, fallback: int) -> bool:
		return level >= int(rules.get(rule_key, fallback))

	func glass_alpha() -> float:
		var r := rng.randf()
		if r < 0.45:
			return MeshKit.GLASS_LIT
		if r < 0.75:
			return MeshKit.GLASS_DIM
		return MeshKit.GLASS_DARK


## 동 하나를 생성하고 최고 높이를 반환한다.
static func _tower(ctx: _Context, center: Vector3, size: Vector2, floors: int, primary: bool) -> float:
	var st := ctx.st
	var style := str(ctx.spec.get("window_style", "punched"))
	# 1층
	MeshKit.box(st, center, Vector3(size.x, ctx.gfh, size.y), ctx.ground)
	if bool(ctx.spec.get("storefront", false)):
		_ribbon(ctx, center, size, ctx.gfh * 0.12, ctx.gfh * 0.68, MeshKit.GLASS_LIT)
	else:
		_windows(ctx, center, size, 0.0, ctx.gfh, "punched")
	var y := ctx.gfh
	var upper := floors - 1
	var setback := ctx.reached("setback_level", 8) and floors >= 4
	var top_count := ceili(floors * float(ctx.rules.get("setback_ratio", 0.3))) if setback else 0
	top_count = mini(top_count, upper)
	var lower_count := upper - top_count
	var top_size := size
	y = _segment(ctx, center, size, y, lower_count, style)
	if top_count > 0:
		var s := float(ctx.rules.get("setback_scale", 0.78))
		top_size = size * s
		# 셋백 테라스 바닥 (옥상 마감색)
		MeshKit.flat_rect(st, center + Vector3(0, y + 0.02, 0), size, MeshKit.hex(ROOF_COLOR))
		y = _segment(ctx, center, top_size, y, top_count, style)

	if ctx.reached("canopy_level", 7):
		_canopy_and_lights(ctx, center, size, y)

	var top := _roof(ctx, center, top_size, y, floors)
	if primary and ctx.reached("crown_level", 10):
		top = _crown(ctx, center, top_size, top)
	return top


## 기준층 묶음. 끝난 높이를 반환한다.
static func _segment(ctx: _Context, center: Vector3, size: Vector2, y: float, count: int, style: String) -> float:
	if count <= 0:
		return y
	var h := count * ctx.fh
	var st := ctx.st
	match style:
		"curtain":
			MeshKit.box(st, center + Vector3(0, y, 0), Vector3(size.x, h, size.y), MeshKit.hex(CURTAIN_GLASS, MeshKit.GLASS_DIM))
			for i in count:
				# 층간 스팬드럴(수평 띠)
				MeshKit.box(st, center + Vector3(0, y + i * ctx.fh, 0), Vector3(size.x + 0.2, 0.55, size.y + 0.2), ctx.facade)
			for cx in [-1, 1]:
				for cz in [-1, 1]:
					MeshKit.box(st, center + Vector3(cx * (size.x * 0.5 - 0.3), y, cz * (size.y * 0.5 - 0.3)), Vector3(0.8, h, 0.8), ctx.facade)
		_:
			MeshKit.box(st, center + Vector3(0, y, 0), Vector3(size.x, h, size.y), ctx.facade)
			for i in count:
				_windows(ctx, center, size, y + i * ctx.fh, ctx.fh, style)
	return y + h


## 한 층의 창문. style: "ribbon"(띠창) / "punched"(개별창)
static func _windows(ctx: _Context, center: Vector3, size: Vector2, y: float, floor_h: float, style: String) -> void:
	if style == "ribbon":
		_ribbon(ctx, center, size, y + floor_h * 0.25, floor_h * 0.5, ctx.glass_alpha())
		return
	var spacing := float(ctx.spec.get("window_spacing", 3.0))
	for face in _faces(center, size):
		var n := maxi(1, int(face.length / spacing))
		var step: float = face.length / n
		for i in n:
			var along: float = -face.length * 0.5 + step * (i + 0.5)
			var c: Vector3 = face.center + face.tangent * along + Vector3(0, y + floor_h * 0.3, 0)
			_window_quad(ctx.st, c, face.tangent, face.normal, step * 0.5, floor_h * 0.5, MeshKit.hex(GLASS_COLOR, ctx.glass_alpha()))


## 네 면을 두르는 수평 유리 띠.
static func _ribbon(ctx: _Context, center: Vector3, size: Vector2, y: float, h: float, alpha: float) -> void:
	for face in _faces(center, size):
		var c: Vector3 = face.center + Vector3(0, y, 0)
		_window_quad(ctx.st, c, face.tangent, face.normal, face.length * 0.92, h, MeshKit.hex(GLASS_COLOR, alpha))


## 면 정보: center(바닥 높이, 면 바로 바깥), tangent(가로 방향), normal(바깥), length
static func _faces(center: Vector3, size: Vector2) -> Array[Dictionary]:
	var e := 0.05
	return [
		{"center": center + Vector3(0, 0, size.y * 0.5 + e), "tangent": Vector3.RIGHT, "normal": Vector3.BACK, "length": size.x},
		{"center": center + Vector3(0, 0, -size.y * 0.5 - e), "tangent": Vector3.RIGHT, "normal": Vector3.FORWARD, "length": size.x},
		{"center": center + Vector3(size.x * 0.5 + e, 0, 0), "tangent": Vector3.BACK, "normal": Vector3.RIGHT, "length": size.y},
		{"center": center + Vector3(-size.x * 0.5 - e, 0, 0), "tangent": Vector3.BACK, "normal": Vector3.LEFT, "length": size.y},
	]


## bottom_center 는 창의 아래쪽 중앙.
static func _window_quad(st: SurfaceTool, bottom_center: Vector3, tangent: Vector3, normal: Vector3, w: float, h: float, color: Color) -> void:
	var hw := tangent * (w * 0.5)
	var up := Vector3(0, h, 0)
	MeshKit.quad(st, bottom_center - hw, bottom_center + hw, bottom_center + hw + up, bottom_center - hw + up, color, normal)


## 레벨 7+: 정면 캐노피, 발광 간판, 모서리 조명 띠.
static func _canopy_and_lights(ctx: _Context, center: Vector3, size: Vector2, top_y: float) -> void:
	var st := ctx.st
	var front_z := center.z + size.y * 0.5
	MeshKit.box(st, Vector3(center.x, ctx.gfh * 0.78, front_z + 1.1), Vector3(size.x * 0.9, 0.3, 2.2), ctx.accent)
	MeshKit.box(st, Vector3(center.x, ctx.gfh * 0.86, front_z + 0.12), Vector3(size.x * 0.6, 0.8, 0.24), MeshKit.hex(LIGHT_COLOR, MeshKit.GLASS_LIT), false, ctx.accent)
	var lit := MeshKit.hex(LIGHT_COLOR, 0.35)
	for cx in [-1, 1]:
		for cz in [-1, 1]:
			MeshKit.box(st, center + Vector3(cx * (size.x * 0.5 + 0.06), ctx.gfh, cz * (size.y * 0.5 + 0.06)), Vector3(0.25, top_y - ctx.gfh, 0.25), lit)


static func _roof(ctx: _Context, center: Vector3, size: Vector2, y: float, floors: int) -> float:
	var st := ctx.st
	if str(ctx.spec.get("roof", "flat")) == "gable":
		var h := minf(size.x, size.y) * 0.35
		MeshKit.gable(st, center + Vector3(0, y, 0), Vector3(size.x + 0.6, h, size.y + 0.6), MeshKit.hex(GABLE_ROOF_COLOR), ctx.facade)
		return y + h
	# 평지붕: 옥상 마감 + 파라펫
	MeshKit.flat_rect(st, center + Vector3(0, y + 0.02, 0), size, MeshKit.hex(ROOF_COLOR))
	var t := 0.35
	var ph := 0.9
	var parapet := ctx.facade.darkened(0.12)
	MeshKit.box(st, center + Vector3(0, y, size.y * 0.5 - t * 0.5), Vector3(size.x, ph, t), parapet)
	MeshKit.box(st, center + Vector3(0, y, -size.y * 0.5 + t * 0.5), Vector3(size.x, ph, t), parapet)
	MeshKit.box(st, center + Vector3(size.x * 0.5 - t * 0.5, y, 0), Vector3(t, ph, size.y - 2 * t), parapet)
	MeshKit.box(st, center + Vector3(-size.x * 0.5 + t * 0.5, y, 0), Vector3(t, ph, size.y - 2 * t), parapet)
	var top := y + ph
	if ctx.reached("rooftop_level", 5) and floors > 1:
		var units := 1 + ctx.level / 4
		for i in units:
			var ux := ctx.rng.randf_range(-0.3, 0.3) * size.x
			var uz := ctx.rng.randf_range(-0.3, 0.3) * size.y
			var s := Vector3(ctx.rng.randf_range(1.6, 2.8), ctx.rng.randf_range(1.0, 1.8), ctx.rng.randf_range(1.6, 2.8))
			s.x = minf(s.x, size.x * 0.4)
			s.z = minf(s.z, size.y * 0.4)
			MeshKit.box(st, center + Vector3(ux, y, uz), s, MeshKit.hex(EQUIP_COLOR))
			top = maxf(top, y + s.y)
	return top


## 레벨 10 시그니처 루프.
static func _crown(ctx: _Context, center: Vector3, size: Vector2, y: float) -> float:
	var st := ctx.st
	match str(ctx.spec.get("crown", "spire")):
		"spire":
			var h := clampf(y * 0.18, 8.0, 26.0)
			MeshKit.box(st, center + Vector3(0, y, 0), Vector3(size.x * 0.35, 2.5, size.y * 0.35), ctx.facade)
			MeshKit.box(st, center + Vector3(0, y + 2.5, 0), Vector3(1.0, h, 1.0), ctx.accent)
			MeshKit.box(st, center + Vector3(0, y + 2.5 + h, 0), Vector3(0.6, 0.8, 0.6), MeshKit.hex(LIGHT_COLOR, MeshKit.GLASS_LIT))
			return y + 3.3 + h
		"lantern":
			var h := ctx.fh * 2.0
			MeshKit.box(st, center + Vector3(0, y, 0), Vector3(size.x * 0.7, h, size.y * 0.7), MeshKit.hex(LIGHT_COLOR, MeshKit.GLASS_LIT), false, ctx.accent)
			MeshKit.box(st, center + Vector3(0, y + h, 0), Vector3(size.x * 0.78, 0.5, size.y * 0.78), ctx.accent)
			return y + h + 0.5
		"garden":
			MeshKit.box(st, center + Vector3(0, y - 0.6, 0), Vector3(size.x * 0.8, 0.8, size.y * 0.8), MeshKit.hex(GREEN_COLOR))
			var r := minf(size.x, size.y) * 0.25
			for i in 3:
				var a := TAU * i / 3.0
				var p := center + Vector3(cos(a) * r, y + 0.2, sin(a) * r)
				MeshKit.cone(st, p, 1.0, 2.4, 6, MeshKit.hex("#3F7F46"))
			MeshKit.box(st, center + Vector3(0, y + 0.2, size.y * 0.42), Vector3(size.x * 0.7, 0.9, 0.2), MeshKit.hex(LIGHT_COLOR, MeshKit.GLASS_LIT), false, ctx.accent)
			return y + 2.6
		_:  # "sign" — 옥상 간판
			MeshKit.box(st, center + Vector3(-size.x * 0.3, y, 0), Vector3(0.2, 1.2, 0.2), MeshKit.hex(EQUIP_COLOR))
			MeshKit.box(st, center + Vector3(size.x * 0.3, y, 0), Vector3(0.2, 1.2, 0.2), MeshKit.hex(EQUIP_COLOR))
			MeshKit.box(st, center + Vector3(0, y + 1.2, 0), Vector3(size.x * 0.8, 1.8, 0.35), MeshKit.hex(LIGHT_COLOR, MeshKit.GLASS_LIT), false, ctx.accent)
			return y + 3.0
