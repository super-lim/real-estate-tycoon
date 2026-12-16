class_name CityMaterials
extends RefCounted
## 공유 머티리얼 캐시. 도시의 거의 모든 메시가 body() 하나를 공유한다 (드로우콜·상태 변경 최소화).

const BODY_SHADER: Shader = preload("res://src/world/render/city_body.gdshader")

static var _body: ShaderMaterial
static var _flat_cache: Dictionary = {}


static func body() -> ShaderMaterial:
	if _body == null:
		_body = ShaderMaterial.new()
		_body.shader = BODY_SHADER
	return _body


## 0 = 낮, 1 = 밤. 모든 창문·가로등 발광 세기를 한 번에 바꾼다.
static func set_night_factor(value: float) -> void:
	body().set_shader_parameter("night_factor", clampf(value, 0.0, 1.0))


## 조명 영향을 받지 않는 단색 머티리얼 (하이라이트 등). alpha < 1 이면 반투명.
static func flat(color: Color) -> StandardMaterial3D:
	var key := color.to_html()
	if not _flat_cache.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = color
		if color.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_flat_cache[key] = m
	return _flat_cache[key]
