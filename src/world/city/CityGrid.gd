class_name CityGrid
extends RefCounted
## CityLayout(플레이 영역) + 시각 전용 외곽 확장 영역.
## 외곽은 플레이 영역의 도로 간격(5셀)을 이어 붙여 "더 큰 도시의 일부"처럼 보이게 한다.

const BLOCK_PERIOD := 5

var layout: CityLayout
var margin: int


func _init(p_layout: CityLayout, p_margin: int = 10) -> void:
	layout = p_layout
	margin = p_margin


func tile(cell: Vector2i) -> String:
	if layout.is_inside(cell):
		return layout.tile_at(cell)
	if posmod(cell.x, BLOCK_PERIOD) == 0 or posmod(cell.y, BLOCK_PERIOD) == 0:
		return CityLayout.TILE_ROAD
	# 결정적 의사 난수로 외곽 공원 배치
	var h := hash(cell) % 100
	return CityLayout.TILE_PARK if h < 8 else CityLayout.TILE_BUILDING


func is_outskirts(cell: Vector2i) -> bool:
	return not layout.is_inside(cell)


func is_road(cell: Vector2i) -> bool:
	return tile(cell) == CityLayout.TILE_ROAD


func road_kind(cell: Vector2i) -> String:
	if not is_road(cell):
		return ""
	var h := is_road(cell + Vector2i.LEFT) or is_road(cell + Vector2i.RIGHT)
	var v := is_road(cell + Vector2i.UP) or is_road(cell + Vector2i.DOWN)
	if h and v:
		return "x"
	return "h" if h else "v"


## 확장 영역 전체의 셀 (min 포함, max 미포함)
func min_cell() -> Vector2i:
	return Vector2i(-margin, -margin)


func max_cell() -> Vector2i:
	return Vector2i(layout.width + margin, layout.depth + margin)


func all_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for z in range(-margin, layout.depth + margin):
		for x in range(-margin, layout.width + margin):
			out.append(Vector2i(x, z))
	return out


## 도로에 접한 방향 목록 (셀 단위 오프셋)
func road_sides(cell: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		if is_road(cell + d):
			out.append(d)
	return out
