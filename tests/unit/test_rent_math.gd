extends TestCase
## ECONOMY_BALANCE.md §5·§7 수치와 일치해야 한다.

var data: GameData


func before_each() -> void:
	data = GameData.load_from_dir()


func test_small_shop_on_neutral_lot() -> void:
	var lot := data.get_lot("OLD-02")  # 수요 1.00
	assert_near(RentMath.occupancy(data, lot), 0.92)
	assert_near(RentMath.gross_per_hour(data, lot, "small_shop", 1), 5520.0, 0.01)
	assert_near(RentMath.maintenance_per_hour(data, "small_shop", 1), 900.0, 0.01)
	assert_near(RentMath.net_per_hour(data, lot, "small_shop", 1), 4620.0, 0.01)
	assert_near(RentMath.net_per_hour(data, lot, "multi_family", 1), 8316.0, 0.01)
	assert_near(RentMath.payback_hours(data, lot, "small_shop"), 6000.0 / 4620.0, 0.001)


func test_level_multiplier_and_occupancy_clamp() -> void:
	var lot := data.get_lot("OLD-02")
	assert_near(RentMath.gross_per_hour(data, lot, "small_shop", 10), 5520.0 * 6.0, 0.01)
	var hot := {"district": "old_town", "demand": 2.0}
	assert_near(RentMath.occupancy(data, hot), 0.98)
