class_name LotState
extends RefCounted
## 플레이어가 보유한 필지 하나.

var lot_id: String = ""
var purchased_at: int = 0
var purchase_price: int = 0
var building: BuildingState = null
## 이 필지에서 지금까지 받은 임대료 합계 (재건축해도 유지, 매각하면 필지와 함께 사라짐) — 투자 성과 표시용
var rent_collected_total: int = 0


func is_empty() -> bool:
	return building == null


func to_dict() -> Dictionary:
	return {
		"lot_id": lot_id, "purchased_at": purchased_at, "purchase_price": purchase_price,
		"building": building.to_dict() if building != null else null,
		"rent_collected_total": rent_collected_total,
	}


static func from_dict(d: Dictionary) -> LotState:
	var l := LotState.new()
	l.lot_id = str(d.get("lot_id", ""))
	l.purchased_at = int(d.get("purchased_at", 0))
	l.purchase_price = int(d.get("purchase_price", 0))
	l.rent_collected_total = int(d.get("rent_collected_total", 0))
	var b = d.get("building")
	if b is Dictionary:
		l.building = BuildingState.from_dict(b)
	return l
