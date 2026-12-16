extends TestCase

var data: GameData
var layout: CityLayout


func before_each() -> void:
	data = GameData.load_from_dir()
	layout = data.get_layout("old_town")


func test_old_town_layout_is_valid() -> void:
	assert_true(layout != null)
	assert_empty(layout.validate())
	assert_eq(layout.width, 16)
	assert_eq(layout.depth, 11)


func test_has_ten_lots() -> void:
	assert_eq(layout.lots.size(), 10)
	assert_eq(layout.cells_of(CityLayout.TILE_LOT).size(), 4 * 2 + 4 * 3 + 2 * 3 + 2 * 4 + 3 * 3)


func test_cell_world_roundtrip() -> void:
	for cell in [Vector2i(0, 0), Vector2i(15, 10), Vector2i(7, 4), Vector2i(-3, 20)]:
		assert_eq(layout.world_to_cell(layout.cell_to_world(cell)), cell)


func test_grid_is_centered_on_origin() -> void:
	assert_eq(layout.origin(), Vector3(-80, 0, -55))
	assert_eq(layout.cell_to_world(Vector2i(0, 0)), Vector3(-75, 0, -50))


func test_lot_rect_world() -> void:
	var lot := layout.get_lot("OLD-10")
	assert_eq(lot.rect, Rect2i(11, 6, 3, 3))
	assert_eq(layout.rect_size_world(lot.rect), Vector2(30, 30))
	assert_eq(layout.rect_center_world(lot.rect), Vector3(-80 + 125, 0, -55 + 75))


func test_lot_lookup_by_cell() -> void:
	assert_eq(layout.lot_id_at(Vector2i(1, 1)), "OLD-01")
	assert_eq(layout.lot_id_at(Vector2i(1, 9)), "OLD-09")
	assert_eq(layout.lot_id_at(Vector2i(0, 0)), "")


func test_road_kind() -> void:
	assert_eq(layout.road_kind(Vector2i(0, 0)), "x")
	assert_eq(layout.road_kind(Vector2i(2, 0)), "h")
	assert_eq(layout.road_kind(Vector2i(5, 2)), "v")
	assert_eq(layout.road_kind(Vector2i(5, 5)), "x")
	assert_eq(layout.road_kind(Vector2i(1, 1)), "")


func test_lot_front_faces_road() -> void:
	# OLD-01 (1,1)-(1,2): 북쪽 z=0과 서쪽 x=0이 도로 — 서쪽 2셀 vs 북쪽 1셀 → 서쪽
	assert_eq(layout.lot_front(layout.get_lot("OLD-01").rect), Vector3(-1, 0, 0))
	# OLD-02 (2,1)-(2,2): 북쪽만 도로
	assert_eq(layout.lot_front(layout.get_lot("OLD-02").rect), Vector3(0, 0, -1))
	# OLD-09 (1,6)-(2,9): 서쪽 4셀, 남쪽 2셀 → 서쪽
	assert_eq(layout.lot_front(layout.get_lot("OLD-09").rect), Vector3(-1, 0, 0))


func test_validate_detects_errors() -> void:
	var bad := CityLayout.from_data(
		{"id": "t", "tile_size": 10, "layout": ["RRR", "RLX", "RL"]},
		[{"id": "A", "district": "t", "tiles": {"x": 1, "z": 1, "w": 1, "d": 1}},
		 {"id": "B", "district": "t", "tiles": {"x": 1, "z": 1, "w": 1, "d": 1}},
		 {"id": "C", "district": "t", "tiles": {"x": 0, "z": 0, "w": 1, "d": 1}}])
	var errors := bad.validate()
	var joined := "\n".join(errors)
	assert_true(joined.contains("invalid tile 'X'"), joined)
	assert_true(joined.contains("row 2 has length 2"), joined)
	assert_true(joined.contains("overlap"), joined)
	assert_true(joined.contains("non-lot tile"), joined)
	assert_true(joined.contains("not assigned"), joined)
