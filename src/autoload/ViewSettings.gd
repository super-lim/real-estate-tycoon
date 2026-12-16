extends Node
## 표시 관련 설정 (그래픽 품질, 시간대). 게임 경제와 무관.

signal quality_changed(preset_id: String)
signal time_of_day_changed(tod: String)

const QUALITY_ORDER: Array[String] = ["low", "medium", "high"]
const TIME_ORDER: Array[String] = ["day", "evening", "night"]
const TIME_LABELS := {"day": "낮", "evening": "저녁", "night": "밤"}

var quality: String = "medium"
var time_of_day: String = "day"


func _ready() -> void:
	var g: Dictionary = DataRegistry.data.graphics
	var is_mobile := OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
	quality = str(g.get("default_mobile" if is_mobile else "default_desktop", "medium"))


func preset() -> Dictionary:
	return DataRegistry.data.graphics.get("presets", {}).get(quality, {})


func quality_label() -> String:
	return str(preset().get("label", quality))


func time_label() -> String:
	return TIME_LABELS.get(time_of_day, time_of_day)


func set_quality(preset_id: String) -> void:
	if not QUALITY_ORDER.has(preset_id) or preset_id == quality:
		return
	quality = preset_id
	quality_changed.emit(quality)


func cycle_quality() -> void:
	set_quality(QUALITY_ORDER[(QUALITY_ORDER.find(quality) + 1) % QUALITY_ORDER.size()])


func set_time_of_day(tod: String) -> void:
	if not TIME_ORDER.has(tod) or tod == time_of_day:
		return
	time_of_day = tod
	time_of_day_changed.emit(time_of_day)


func cycle_time_of_day() -> void:
	set_time_of_day(TIME_ORDER[(TIME_ORDER.find(time_of_day) + 1) % TIME_ORDER.size()])
