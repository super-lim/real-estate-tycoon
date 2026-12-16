class_name PropScatter
extends RefCounted
## 가로수·가로등 배치 → MultiMesh. 인스턴스 순서는 결정적으로 섞여 있어
## visible_instance_count 를 줄이면 무작위 부분집합만 보인다 (품질 프리셋 밀도 조절용).

const SIDEWALK_H := CityMeshBuilder.SIDEWALK_H


static func tree_mesh() -> ArrayMesh:
	var st := MeshKit.begin()
	MeshKit.box(st, Vector3.ZERO, Vector3(0.35, 1.6, 0.35), MeshKit.hex("#6B4F3A"))
	MeshKit.cone(st, Vector3(0, 1.2, 0), 1.6, 2.6, 7, MeshKit.hex("#4C8B47"))
	MeshKit.cone(st, Vector3(0, 2.6, 0), 1.15, 2.0, 7, MeshKit.hex("#5FA055"))
	return MeshKit.commit(st)


## 팔은 로컬 +X 방향 (도로 쪽으로 회전시켜 배치)
static func lamp_mesh() -> ArrayMesh:
	var st := MeshKit.begin()
	var metal := MeshKit.hex("#4A5058")
	MeshKit.box(st, Vector3.ZERO, Vector3(0.18, 6.0, 0.18), metal)
	MeshKit.box(st, Vector3(0.7, 5.85, 0), Vector3(1.4, 0.12, 0.12), metal)
	MeshKit.box(st, Vector3(1.3, 5.6, 0), Vector3(0.6, 0.22, 0.36), MeshKit.hex("#FFE7B0", MeshKit.GLASS_LIT), true, metal)
	return MeshKit.commit(st)


## 반환: { "trees": Array[Transform3D], "lamps": Array[Transform3D] }
static func scatter(grid: CityGrid, prop_margin: int, seed_value: int = 7) -> Dictionary:
	var layout := grid.layout
	var ts := layout.tile_size
	var rng := RandomNumberGenerator.new()
	var trees: Array[Transform3D] = []
	var lamps: Array[Transform3D] = []
	for z in range(-prop_margin, layout.depth + prop_margin):
		for x in range(-prop_margin, layout.width + prop_margin):
			var cell := Vector2i(x, z)
			var t := grid.tile(cell)
			if t == CityLayout.TILE_ROAD:
				continue
			rng.seed = hash([seed_value, cell])
			var c := layout.cell_to_world(cell) + Vector3(0, SIDEWALK_H, 0)
			if t == CityLayout.TILE_PARK:
				for i in 3:
					var p := c + Vector3(rng.randf_range(-3.2, 3.2), 0, rng.randf_range(-3.2, 3.2))
					trees.append(_xf(p, rng.randf() * TAU, rng.randf_range(0.8, 1.25)))
			if t == CityLayout.TILE_LOT:
				continue
			for side in grid.road_sides(cell):
				var dir := Vector3(side.x, 0, side.y)
				var tangent := Vector3(-dir.z, 0, dir.x)
				var edge := c + dir * (ts * 0.5 - 0.8)
				trees.append(_xf(edge + tangent * rng.randf_range(-2.5, 0.5), rng.randf() * TAU, rng.randf_range(0.75, 1.0)))
				if posmod(x + z, 2) == 0:
					# 팔(+X)이 도로(dir)를 향하도록 회전
					var yaw := atan2(-dir.z, dir.x)
					lamps.append(_xf(edge + tangent * 3.2, yaw, 1.0))
	_shuffle(trees, rng)
	_shuffle(lamps, rng)
	return {"trees": trees, "lamps": lamps}


static func _xf(pos: Vector3, yaw: float, s: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), pos)


static func _shuffle(arr: Array[Transform3D], rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


static func make_multimesh(mesh: Mesh, transforms: Array[Transform3D]) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
	return mm
