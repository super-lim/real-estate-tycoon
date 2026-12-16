class_name OfflineReport
extends RefCounted
## 부재 중 결과 요약 (접속 시 팝업용).
##   { away_sec, rent_gained, collectable, completed, upgraded, capped }
## 보여줄 내용이 없으면 빈 Dictionary.

## 이보다 짧은 부재는 요약하지 않는다
const MIN_AWAY_SEC := 60


static func build(s: PlayerState, d: GameData, events: Array[Dictionary], away: int, gained: int) -> Dictionary:
	if away < MIN_AWAY_SEC:
		return {}
	var completed := 0
	var upgraded := 0
	for e in events:
		match str(e.get("type", "")):
			"construction_completed":
				completed += 1
			"upgrade_completed":
				upgraded += 1
	var capped := 0
	for id in s.lots:
		var b: BuildingState = s.lots[id].building
		if Settlement.earns_rent(b) and b.rent_buffer > 0 and b.rent_buffer >= Settlement.buffer_cap(d, d.get_lot(id), b):
			capped += 1
	var collectable := Settlement.total_buffer(s)
	if gained <= 0 and completed == 0 and upgraded == 0:
		return {}
	return {"away_sec": away, "rent_gained": gained, "collectable": collectable, "completed": completed, "upgraded": upgraded, "capped": capped}
