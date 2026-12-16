extends TestCase


func test_thousands() -> void:
	assert_eq(Format.thousands(0), "0")
	assert_eq(Format.thousands(999), "999")
	assert_eq(Format.thousands(1000), "1,000")
	assert_eq(Format.thousands(1234567), "1,234,567")
	assert_eq(Format.thousands(-45000), "-45,000")


func test_money_short() -> void:
	assert_eq(Format.money_short(9999), "9,999")
	assert_eq(Format.money_short(10000), "1만")
	assert_eq(Format.money_short(12500), "1.25만")
	assert_eq(Format.money_short(120000000), "1.2억")
	assert_eq(Format.money_short(-30000), "-3만")


func test_duration() -> void:
	assert_eq(Format.duration(45), "45초")
	assert_eq(Format.duration(120), "2분")
	assert_eq(Format.duration(125), "2분 5초")
	assert_eq(Format.duration(3600), "1시간")
	assert_eq(Format.duration(3900), "1시간 5분")
