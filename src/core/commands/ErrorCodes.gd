class_name ErrorCodes
extends RefCounted
## 커맨드 오류 코드와 한국어 메시지. (다국어 지원 시 번역 키로 전환)

const UNKNOWN_COMMAND := "ERR_UNKNOWN_COMMAND"
const UNKNOWN_LOT := "ERR_UNKNOWN_LOT"
const UNKNOWN_BUILDING := "ERR_UNKNOWN_BUILDING"
const LOT_ALREADY_OWNED := "ERR_LOT_ALREADY_OWNED"
const LOT_NOT_OWNED := "ERR_LOT_NOT_OWNED"
const LOT_NOT_EMPTY := "ERR_LOT_NOT_EMPTY"
const NOT_ENOUGH_CASH := "ERR_NOT_ENOUGH_CASH"
const BUILDING_NOT_ALLOWED := "ERR_BUILDING_NOT_ALLOWED"
const GRADE_REQUIRED := "ERR_GRADE_REQUIRED"
const ASSETS_REQUIRED := "ERR_ASSETS_REQUIRED"
const JOB_SLOTS_FULL := "ERR_JOB_SLOTS_FULL"
const NO_BUILDING := "ERR_NO_BUILDING"
const BUILDING_BUSY := "ERR_BUILDING_BUSY"
const MAX_LEVEL := "ERR_MAX_LEVEL"
const NOTHING_TO_COLLECT := "ERR_NOTHING_TO_COLLECT"

const MESSAGES_KO := {
	UNKNOWN_COMMAND: "알 수 없는 명령입니다",
	UNKNOWN_LOT: "존재하지 않는 필지입니다",
	UNKNOWN_BUILDING: "존재하지 않는 건물 종류입니다",
	LOT_ALREADY_OWNED: "이미 보유한 필지입니다",
	LOT_NOT_OWNED: "보유하지 않은 필지입니다",
	LOT_NOT_EMPTY: "이미 건물이 있는 필지입니다",
	NOT_ENOUGH_CASH: "현금이 {short} 부족합니다",
	BUILDING_NOT_ALLOWED: "이 필지에는 지을 수 없는 건물입니다",
	GRADE_REQUIRED: "회사 등급 {grade}({grade_name}) 필요",
	ASSETS_REQUIRED: "총자산 {assets_text} 필요",
	JOB_SLOTS_FULL: "건설 슬롯이 가득 찼습니다 ({max}개)",
	NO_BUILDING: "건물이 없는 필지입니다",
	BUILDING_BUSY: "공사 또는 업그레이드가 진행 중입니다",
	MAX_LEVEL: "최고 레벨입니다 (Lv.{max})",
	NOTHING_TO_COLLECT: "받을 임대료가 없습니다",
}


static func message(code: String, params: Dictionary = {}) -> String:
	var p := params.duplicate()
	if p.has("short"):
		p.short = "₩" + Format.thousands(int(p.short))
	if p.has("assets"):
		p["assets_text"] = "₩" + Format.money_short(int(p.assets))
	return str(MESSAGES_KO.get(code, code)).format(p)
