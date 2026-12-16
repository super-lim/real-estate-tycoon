class_name SaveCodec
extends RefCounted
## 저장 데이터 직렬화 + 버전 마이그레이션.
## 포맷을 바꿀 때: SAVE_VERSION 을 올리고 _migrate 에 단계 추가, 테스트 추가.

const SAVE_VERSION := 1


static func encode(state: PlayerState, saved_at: int) -> String:
	var d := state.to_dict()
	d["version"] = SAVE_VERSION
	d["saved_at"] = saved_at
	return JSON.stringify(d, "\t")


## 반환: { "ok": bool, "state": PlayerState, "error": String, "saved_at": int }
static func decode(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return {"ok": false, "error": "corrupted"}
	var d: Dictionary = json.data
	var version := int(d.get("version", 0))
	if version > SAVE_VERSION:
		return {"ok": false, "error": "newer_version"}
	if version < 1:
		return {"ok": false, "error": "invalid_version"}
	d = _migrate(d, version)
	var state := PlayerState.from_dict(d)
	if state.cash < 0:
		return {"ok": false, "error": "invalid_values"}
	return {"ok": true, "state": state, "error": "", "saved_at": int(d.get("saved_at", 0))}


static func _migrate(d: Dictionary, from_version: int) -> Dictionary:
	var v := from_version
	# 예: if v == 1: d = _v1_to_v2(d); v = 2
	while v < SAVE_VERSION:
		v += 1
	d["version"] = v
	return d
