class_name CityLayout
extends RefCounted
## 지역(구역)의 타일 그리드와 필지 배치를 표현하는 순수 데이터 클래스.
## 좌표계: 셀(x, z) → 월드. 그리드 중심이 월드 원점. 1셀 = tile_size 미터. y는 항상 0(지면).

const TILE_ROAD := "R"
const TILE_LOT := "L"
const TILE_BUILDING := "B"
const TILE_PARK := "P"
const VALID_TILES: Array[String] = [TILE_ROAD, TILE_LOT, TILE_BUILDING, TILE_PARK]

var district_id: String = ""
var tile_size: float = 10.0
var width: int = 0
var depth: int = 0
var rows: PackedStringArray = PackedStringArray()
## 각 원소: { "id": String, "rect": Rect2i (셀 단위, position=(x,z)), "data": Dictionary }
var lots: Array[Dictionary] = []
var _lot_by_cell: Dictionary = {}  # Vector2i -> lot id
var _lot_by_id: Dictionary = {}  # lot id -> 원소


static func from_data(district: Dictionary, all_lots: Array) -> CityLayout:
	var layout := CityLayout.new()
	layout.district_id = str(district.get("id", ""))
	layout.tile_size = float(district.get("tile_size", 10.0))
	for row in district.get("layout", []):
		layout.rows.append(str(row))
	layout.depth = layout.rows.size()
	layout.width = layout.rows[0].length() if layout.depth > 0 else 0
	for lot in all_lots:
		if str(lot.get("district", "")) != layout.district_id:
			continue
		var t: Dictionary = lot.get("tiles", {})
		var rect := Rect2i(int(t.get("x", 0)), int(t.get("z", 0)), int(t.get("w", 1)), int(t.get("d", 1)))
		var id := str(lot.get("id", ""))
		var entry := {"id": id, "rect": rect, "data": lot}
		layout.lots.append(entry)
		layout._lot_by_id[id] = entry
		for z in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				layout._lot_by_cell[Vector2i(x, z)] = id
	return layout


## 구조 검증. 오류 메시지 목록을 반환한다 (비어 있으면 정상).
func validate() -> PackedStringArray:
	var errors := PackedStringArray()
	if depth == 0 or width == 0:
		errors.append("layout '%s' is empty" % district_id)
		return errors
	for z in depth:
		if rows[z].length() != width:
			errors.append("row %d has length %d, expected %d" % [z, rows[z].length(), width])
		for x in rows[z].length():
			if not VALID_TILES.has(rows[z][x]):
				errors.append("invalid tile '%s' at (%d,%d)" % [rows[z][x], x, z])
	var seen := {}
	var ids := {}
	for lot in lots:
		var id: String = lot.id
		if ids.has(id):
			errors.append("duplicate lot id %s" % id)
		ids[id] = true
		var rect: Rect2i = lot.rect
		if rect.size.x <= 0 or rect.size.y <= 0:
			errors.append("lot %s has empty tile rect" % id)
			continue
		for z in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var cell := Vector2i(x, z)
				if not is_inside(cell):
					errors.append("lot %s covers cell (%d,%d) outside layout" % [id, x, z])
					continue
				if tile_at(cell) != TILE_LOT:
					errors.append("lot %s covers non-lot tile '%s' at (%d,%d)" % [id, tile_at(cell), x, z])
				if seen.has(cell):
					errors.append("lots %s and %s overlap at (%d,%d)" % [seen[cell], id, x, z])
				seen[cell] = id
	for z in depth:
		for x in width:
			var cell := Vector2i(x, z)
			if tile_at(cell) == TILE_LOT and not seen.has(cell):
				errors.append("lot tile at (%d,%d) is not assigned to any lot" % [x, z])
	return errors


func is_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < depth


func tile_at(cell: Vector2i) -> String:
	if not is_inside(cell) or cell.x >= rows[cell.y].length():
		return ""
	return rows[cell.y][cell.x]


func is_road(cell: Vector2i) -> bool:
	return tile_at(cell) == TILE_ROAD


func cells_of(kind: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for z in depth:
		for x in width:
			if tile_at(Vector2i(x, z)) == kind:
				out.append(Vector2i(x, z))
	return out


func lot_id_at(cell: Vector2i) -> String:
	return _lot_by_cell.get(cell, "")


func get_lot(id: String) -> Dictionary:
	return _lot_by_id.get(id, {})


## 월드 공간에서 그리드의 (x=0, z=0) 모서리 위치.
func origin() -> Vector3:
	return Vector3(-width * tile_size * 0.5, 0.0, -depth * tile_size * 0.5)


func world_size() -> Vector2:
	return Vector2(width * tile_size, depth * tile_size)


## 그리드 밖 셀도 계산 가능 (외곽 장식용).
func cell_to_world(cell: Vector2i) -> Vector3:
	return origin() + Vector3((cell.x + 0.5) * tile_size, 0.0, (cell.y + 0.5) * tile_size)


func world_to_cell(p: Vector3) -> Vector2i:
	var o := origin()
	return Vector2i(floori((p.x - o.x) / tile_size), floori((p.z - o.z) / tile_size))


func rect_center_world(rect: Rect2i) -> Vector3:
	return origin() + Vector3((rect.position.x + rect.size.x * 0.5) * tile_size, 0.0, (rect.position.y + rect.size.y * 0.5) * tile_size)


func rect_size_world(rect: Rect2i) -> Vector2:
	return Vector2(rect.size.x * tile_size, rect.size.y * tile_size)


## 도로 셀의 형태: "h"(가로), "v"(세로), "x"(교차로/분기), "" (도로 아님)
func road_kind(cell: Vector2i) -> String:
	if not is_road(cell):
		return ""
	var h := is_road(cell + Vector2i.LEFT) or is_road(cell + Vector2i.RIGHT)
	var v := is_road(cell + Vector2i.UP) or is_road(cell + Vector2i.DOWN)
	if h and v:
		return "x"
	return "h" if h else "v"


## 필지가 접한 도로 방향 (월드 단위 벡터, ±X 또는 ±Z). 가장 많이 접한 변을 선택.
## 동률이면 +Z(기본 카메라 쪽) → -Z → +X → -X 순으로 우선.
func lot_front(rect: Rect2i) -> Vector3:
	var counts := {
		Vector3(0, 0, 1): 0, Vector3(0, 0, -1): 0, Vector3(1, 0, 0): 0, Vector3(-1, 0, 0): 0,
	}
	for x in range(rect.position.x, rect.end.x):
		if is_road(Vector2i(x, rect.end.y)):
			counts[Vector3(0, 0, 1)] += 1
		if is_road(Vector2i(x, rect.position.y - 1)):
			counts[Vector3(0, 0, -1)] += 1
	for z in range(rect.position.y, rect.end.y):
		if is_road(Vector2i(rect.end.x, z)):
			counts[Vector3(1, 0, 0)] += 1
		if is_road(Vector2i(rect.position.x - 1, z)):
			counts[Vector3(-1, 0, 0)] += 1
	var best := Vector3(0, 0, 1)
	var best_count := -1
	for dir in [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]:
		if counts[dir] > best_count:
			best = dir
			best_count = counts[dir]
	return best
