class_name CityMeshBuilder
extends RefCounted
## 정적 도시 지오메트리 생성 (지면·보도·도로 표시·기존 건물). 결과는 소수의 병합 메시.

const SIDEWALK_H := 0.15
const ASPHALT := "#353A42"
const SIDEWALK := "#A29D94"
const GRASS := "#5E8F4B"
const FAR_GROUND := "#55684C"
const MARKING := "#E9E3CF"
const FILLER_PALETTE := ["#C9B79C", "#B88B6E", "#A9A29A", "#D6CCBC", "#9C7B66", "#C4C9CE", "#B6A58E", "#8F9AA3"]
const FILLER_ROOF := "#6F757C"
const FILLER_GABLE := "#5C4239"


static func build_ground(grid: CityGrid) -> ArrayMesh:
	var st := MeshKit.begin()
	var layout := grid.layout
	var ts := layout.tile_size
	var o := layout.origin()
	var mn := grid.min_cell()
	var mx := grid.max_cell()
	var ext_min := o + Vector3(mn.x * ts, 0, mn.y * ts)
	var ext_size := Vector2((mx.x - mn.x) * ts, (mx.y - mn.y) * ts)
	var ext_center := ext_min + Vector3(ext_size.x * 0.5, 0, ext_size.y * 0.5)
	# 먼 지면 + 확장 영역 아스팔트
	MeshKit.flat_rect(st, Vector3(0, -0.05, 0), Vector2(4000, 4000), MeshKit.hex(FAR_GROUND))
	MeshKit.flat_rect(st, ext_center, ext_size, MeshKit.hex(ASPHALT))
	var sidewalk := MeshKit.hex(SIDEWALK)
	var grass := MeshKit.hex(GRASS)
	var marking := MeshKit.hex(MARKING)
	for cell in grid.all_cells():
		var c := layout.cell_to_world(cell)
		var t := grid.tile(cell)
		if t == CityLayout.TILE_ROAD:
			_road_markings(st, grid, cell, c, ts, marking)
			continue
		MeshKit.box(st, c, Vector3(ts, SIDEWALK_H, ts), sidewalk)
		if t == CityLayout.TILE_PARK:
			_park_grass(st, grid, cell, c, ts, grass)
	return MeshKit.commit(st)


## 공원 잔디: 이웃도 공원이면 그 방향으로 끝까지 채워 하나의 녹지로 보이게 한다.
static func _park_grass(st: SurfaceTool, grid: CityGrid, cell: Vector2i, c: Vector3, ts: float, color: Color) -> void:
	var inset := ts * 0.12
	var l := 0.0 if grid.tile(cell + Vector2i.LEFT) == CityLayout.TILE_PARK else inset
	var r := 0.0 if grid.tile(cell + Vector2i.RIGHT) == CityLayout.TILE_PARK else inset
	var u := 0.0 if grid.tile(cell + Vector2i.UP) == CityLayout.TILE_PARK else inset
	var d := 0.0 if grid.tile(cell + Vector2i.DOWN) == CityLayout.TILE_PARK else inset
	var size := Vector2(ts - l - r, ts - u - d)
	var center := c + Vector3((l - r) * 0.5, SIDEWALK_H + 0.01, (u - d) * 0.5)
	MeshKit.flat_rect(st, center, size, color)


static func _road_markings(st: SurfaceTool, grid: CityGrid, cell: Vector2i, c: Vector3, ts: float, color: Color) -> void:
	var kind := grid.road_kind(cell)
	var y := Vector3(0, 0.01, 0)
	if kind == "h":
		MeshKit.flat_rect(st, c + y, Vector2(ts * 0.3, 0.25), color)
		for side in [-1, 1]:
			if grid.road_kind(cell + Vector2i(side, 0)) == "x":
				_crosswalk(st, c + y + Vector3(side * ts * 0.32, 0, 0), true, ts, color)
	elif kind == "v":
		MeshKit.flat_rect(st, c + y, Vector2(0.25, ts * 0.3), color)
		for side in [-1, 1]:
			if grid.road_kind(cell + Vector2i(0, side)) == "x":
				_crosswalk(st, c + y + Vector3(0, 0, side * ts * 0.32), false, ts, color)


## horizontal_road=true: 차량이 X 방향으로 다니는 도로 → 줄무늬는 X로 길고 Z로 반복
static func _crosswalk(st: SurfaceTool, center: Vector3, horizontal_road: bool, ts: float, color: Color) -> void:
	var count := 6
	var span := ts * 0.8
	for i in count:
		var off := -span * 0.5 + span * (i + 0.5) / count
		if horizontal_road:
			MeshKit.flat_rect(st, center + Vector3(0, 0, off), Vector2(2.2, 0.7), color)
		else:
			MeshKit.flat_rect(st, center + Vector3(off, 0, 0), Vector2(0.7, 2.2), color)


## 기존 건물(비소유, 장식). outskirts=true 면 외곽 셀만, false 면 플레이 영역 셀만.
static func build_fillers(grid: CityGrid, outskirts: bool, seed_value: int = 1) -> ArrayMesh:
	var st := MeshKit.begin()
	var layout := grid.layout
	var ts := layout.tile_size
	var rng := RandomNumberGenerator.new()
	for cell in grid.all_cells():
		if grid.is_outskirts(cell) != outskirts or grid.tile(cell) != CityLayout.TILE_BUILDING:
			continue
		rng.seed = hash([seed_value, cell])
		var c := layout.cell_to_world(cell) + Vector3(0, SIDEWALK_H, 0)
		var w := ts - rng.randf_range(4.2, 5.4)
		var d := ts - rng.randf_range(4.2, 5.4)
		var floors := rng.randi_range(2, 6)
		if outskirts:
			floors = rng.randi_range(2, 5) if rng.randf() < 0.85 else rng.randi_range(6, 9)
		var fh := 3.1
		var color := MeshKit.hex(FILLER_PALETTE[rng.randi() % FILLER_PALETTE.size()])
		var h := floors * fh
		MeshKit.box(st, c, Vector3(w, h, d), color, false, MeshKit.hex(FILLER_ROOF))
		for f in floors:
			var y := f * fh + fh * 0.3
			var alpha: float = [MeshKit.GLASS_LIT, MeshKit.GLASS_DIM, MeshKit.GLASS_DARK, MeshKit.GLASS_DARK][rng.randi() % 4]
			var glass := MeshKit.hex("#33475A", alpha)
			for face in [
				[Vector3(0, 0, d * 0.5 + 0.04), Vector3.RIGHT, Vector3.BACK, w],
				[Vector3(0, 0, -d * 0.5 - 0.04), Vector3.RIGHT, Vector3.FORWARD, w],
				[Vector3(w * 0.5 + 0.04, 0, 0), Vector3.BACK, Vector3.RIGHT, d],
				[Vector3(-w * 0.5 - 0.04, 0, 0), Vector3.BACK, Vector3.LEFT, d],
			]:
				var bc: Vector3 = c + face[0] + Vector3(0, y, 0)
				var hw: Vector3 = face[1] * (face[3] * 0.4)
				var up := Vector3(0, fh * 0.42, 0)
				MeshKit.quad(st, bc - hw, bc + hw, bc + hw + up, bc - hw + up, glass, face[2])
		if floors <= 3 and rng.randf() < 0.6:
			MeshKit.gable(st, c + Vector3(0, h, 0), Vector3(w + 0.5, minf(w, d) * 0.3, d + 0.5), MeshKit.hex(FILLER_GABLE), color)
	return MeshKit.commit(st)
