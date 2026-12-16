class_name CommandResult
extends RefCounted
## 커맨드 실행 결과. events 는 UI/연출용 알림 목록 (예: {"type": "lot_purchased", "lot_id": "OLD-01"}).

var ok: bool = false
var error_code: String = ""
var params: Dictionary = {}
var events: Array[Dictionary] = []


static func success(p_events: Array[Dictionary] = []) -> CommandResult:
	var r := CommandResult.new()
	r.ok = true
	r.events = p_events
	return r


static func fail(code: String, p_params: Dictionary = {}) -> CommandResult:
	var r := CommandResult.new()
	r.error_code = code
	r.params = p_params
	return r


func message() -> String:
	return "" if ok else ErrorCodes.message(error_code, params)
