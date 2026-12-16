class_name UpgradeMath
extends RefCounted
## 업그레이드 비용·시간 (ECONOMY_BALANCE.md §3)
##   upgrade_cost(L) = construction_cost × upgrade_cost_ratio × upgrade_cost_growth^(L−1)
##   upgrade_time(L) = build_time × upgrade_time_ratio × upgrade_time_growth^(L−1)
## L = 현재 레벨 (L → L+1)


static func cost(data: GameData, building_id: String, level: int) -> int:
	var b := data.get_building(building_id)
	var e := data.economy
	return roundi(float(b.get("construction_cost", 0)) * float(e.get("upgrade_cost_ratio", 0.35)) * pow(float(e.get("upgrade_cost_growth", 1.5)), level - 1))


static func time_sec(data: GameData, building_id: String, level: int) -> int:
	var b := data.get_building(building_id)
	var e := data.economy
	return maxi(1, roundi(float(b.get("build_time_sec", 0)) * float(e.get("upgrade_time_ratio", 0.5)) * pow(float(e.get("upgrade_time_growth", 1.4)), level - 1)))


## 필지와 전역 한도 중 작은 값
static func max_level(data: GameData, lot: Dictionary) -> int:
	return mini(int(lot.get("max_level", 10)), int(data.economy.get("max_level", 10)))


## 업그레이드로 늘어나는 시간당 순임대 (원)
static func net_gain_per_hour(data: GameData, lot: Dictionary, building_id: String, level: int) -> float:
	return RentMath.net_per_hour(data, lot, building_id, level + 1) - RentMath.net_per_hour(data, lot, building_id, level)
