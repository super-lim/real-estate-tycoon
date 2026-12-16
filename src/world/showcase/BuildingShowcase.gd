extends Node3D
## 개발용 쇼케이스: 건물 5종 × 레벨 1/4/7/10 을 나란히 배치해 외형 단계를 비교한다.
## 실행: 에디터에서 이 씬을 열고 F6, 또는 SCENE=res://src/world/showcase/BuildingShowcase.tscn tools/screenshot.sh out.png

const LEVELS := [1, 4, 7, 10]
const LOT_SIZES := {
	"small_shop": Vector2(8.8, 18.8), "multi_family": Vector2(8.8, 18.8), "officetel": Vector2(18.8, 18.8),
	"apartment": Vector2(28.8, 18.8), "office": Vector2(28.8, 28.8),
}
const COL_SPACING := 42.0
const ROW_SPACING := 44.0
const FONT := preload("res://assets/fonts/pretendard/Pretendard-SemiBold.otf")


func _ready() -> void:
	var data: GameData = DataRegistry.data
	add_child(CityEnvironment.new())
	var ground := MeshInstance3D.new()
	var st := MeshKit.begin()
	MeshKit.flat_rect(st, Vector3.ZERO, Vector2(600, 600), MeshKit.hex("#A29D94"))
	ground.mesh = MeshKit.commit(st)
	add_child(ground)

	var types: Array[String] = data.building_order
	for row in types.size():
		var type_id := types[row]
		for col in LEVELS.size():
			var level: int = LEVELS[col]
			var pos := Vector3((col - 1.5) * COL_SPACING, 0, (2 - row) * ROW_SPACING)
			var size: Vector2 = LOT_SIZES.get(type_id, Vector2(18.8, 18.8))
			var pad := MeshInstance3D.new()
			var pst := MeshKit.begin()
			MeshKit.box(pst, Vector3.ZERO, Vector3(size.x + 1.2, 0.2, size.y + 1.2), MeshKit.hex("#8C8275"))
			pad.mesh = MeshKit.commit(pst)
			pad.position = pos
			add_child(pad)
			var result := BuildingVisualBuilder.build(data.get_visual(type_id), data.visual_rules, level, size, row * 10 + col)
			var mi := MeshInstance3D.new()
			mi.mesh = result.mesh
			mi.position = pos + Vector3(0, 0.2, 0)
			add_child(mi)
			var label := Label3D.new()
			label.text = "%s Lv.%d" % [data.get_building(type_id).name, level]
			label.font = FONT
			label.font_size = 48
			label.outline_size = 10
			label.pixel_size = 0.07
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.position = pos + Vector3(0, 2.0, size.y * 0.5 + 5.0)
			label.outline_modulate = Color("#0F1B2D")
			add_child(label)

	var cam := Camera3D.new()
	cam.fov = 40
	cam.far = 2000
	add_child(cam)
	cam.position = Vector3(-20, 120, 250)
	cam.look_at(Vector3(0, 22, -15))
	cam.make_current()
	var dev := DevCommandLine.new()
	add_child(dev)
