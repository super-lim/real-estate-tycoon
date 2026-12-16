extends TestCase

var data: GameData


func before_each() -> void:
	data = GameData.load_from_dir()


func test_all_data_files_valid() -> void:
	assert_empty(data.validate())


func test_mvp_buildings_present_in_order() -> void:
	assert_eq(data.building_order, ["small_shop", "multi_family", "officetel", "apartment", "office"] as Array[String])


func test_economy_v01_values() -> void:
	# ECONOMY_BALANCE.md §4 와 일치해야 한다
	assert_eq(int(data.economy.starting_cash), 30000)
	assert_eq(int(data.economy.rent_time_scale), 60)
	assert_eq(int(data.economy.offline_cap_hours), 8)


func test_representative_totals_match_design_table() -> void:
	# 건설비 + 대표 필지가 = 원안 합계 (ECONOMY_BALANCE.md §5)
	var expected := {"small_shop": 10000, "multi_family": 20000, "officetel": 50000, "apartment": 120000, "office": 300000}
	var rep_land := {"small_shop": 4000, "multi_family": 4000, "officetel": 12000, "apartment": 45000, "office": 70000}
	for id in expected:
		assert_eq(int(data.get_building(id).construction_cost) + rep_land[id], expected[id], id)


func test_validate_catches_bad_reference() -> void:
	data.lots[0]["allowed_types"] = ["casino"]
	var joined := "\n".join(data.validate())
	assert_true(joined.contains("unknown building type casino"), joined)
