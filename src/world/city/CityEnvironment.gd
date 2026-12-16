class_name CityEnvironment
extends Node3D
## 하늘·태양·환경광·안개와 시간대(낮/저녁/밤) 전환. 시각 효과 전용 (경제와 무관).

const PRESETS := {
	"day": {
		"sun_rot": Vector3(-48, -38, 0), "sun_color": Color("#FFF0D6"), "sun_energy": 0.92,
		"sky_top": Color("#3D7BD1"), "sky_horizon": Color("#BFD8EE"), "ground_horizon": Color("#C7D3DC"),
		"ambient": 0.38, "fog": Color("#B9CDE0"), "night": 0.0, "exposure": 0.95,
	},
	"evening": {
		"sun_rot": Vector3(-14, -70, 0), "sun_color": Color("#FFB070"), "sun_energy": 1.0,
		"sky_top": Color("#34478A"), "sky_horizon": Color("#F3A46A"), "ground_horizon": Color("#B98670"),
		"ambient": 0.42, "fog": Color("#D9A07E"), "night": 0.55, "exposure": 1.0,
	},
	"night": {
		"sun_rot": Vector3(-55, 25, 0), "sun_color": Color("#8EA6FF"), "sun_energy": 0.22,
		"sky_top": Color("#040915"), "sky_horizon": Color("#18284A"), "ground_horizon": Color("#141C2C"),
		"ambient": 0.3, "fog": Color("#141E33"), "night": 1.0, "exposure": 1.05,
	},
}
const TRANSITION_SEC := 1.6

var sun: DirectionalLight3D
var world_env: WorldEnvironment
var env: Environment
var sky_mat: ProceduralSkyMaterial

var _from: Dictionary = {}
var _to: Dictionary = {}
var _t := 1.0


func _ready() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_density = 0.0009
	env.fog_sky_affect = 0.25
	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.shadow_blur = 1.0
	add_child(sun)
	set_time_of_day(ViewSettings.time_of_day, false)
	ViewSettings.time_of_day_changed.connect(func(tod: String) -> void: set_time_of_day(tod, true))


func set_time_of_day(tod: String, animate: bool) -> void:
	var target: Dictionary = PRESETS.get(tod, PRESETS.day)
	_from = _current() if animate and not _to.is_empty() else target
	_to = target
	_t = 0.0 if animate else 1.0
	_apply(_to if not animate else _from)
	set_process(animate)


func apply_quality(preset: Dictionary) -> void:
	sun.shadow_enabled = bool(preset.get("shadows", true))
	sun.directional_shadow_max_distance = float(preset.get("shadow_distance", 260))
	RenderingServer.directional_shadow_atlas_set_size(int(preset.get("shadow_atlas", 2048)), true)


func _process(delta: float) -> void:
	_t = minf(_t + delta / TRANSITION_SEC, 1.0)
	var e := ease(_t, -2.0)
	var mixed := {}
	for key in _to:
		mixed[key] = _lerp_value(_from[key], _to[key], e)
	_apply(mixed)
	if _t >= 1.0:
		set_process(false)


func _current() -> Dictionary:
	return {
		"sun_rot": sun.rotation_degrees, "sun_color": sun.light_color, "sun_energy": sun.light_energy,
		"sky_top": sky_mat.sky_top_color, "sky_horizon": sky_mat.sky_horizon_color, "ground_horizon": sky_mat.ground_horizon_color,
		"ambient": env.ambient_light_energy, "fog": env.fog_light_color, "night": _to.get("night", 0.0) if _t >= 1.0 else _lerp_value(_from.night, _to.night, ease(_t, -2.0)),
		"exposure": env.tonemap_exposure,
	}


static func _lerp_value(a: Variant, b: Variant, t: float) -> Variant:
	if a is Color:
		return (a as Color).lerp(b, t)
	if a is Vector3:
		return (a as Vector3).lerp(b, t)
	return lerpf(float(a), float(b), t)


func _apply(p: Dictionary) -> void:
	sun.rotation_degrees = p.sun_rot
	sun.light_color = p.sun_color
	sun.light_energy = p.sun_energy
	sky_mat.sky_top_color = p.sky_top
	sky_mat.sky_horizon_color = p.sky_horizon
	sky_mat.ground_horizon_color = p.ground_horizon
	sky_mat.ground_bottom_color = (p.ground_horizon as Color).darkened(0.5)
	env.ambient_light_energy = p.ambient
	env.fog_light_color = p.fog
	env.tonemap_exposure = p.exposure
	CityMaterials.set_night_factor(p.night)
