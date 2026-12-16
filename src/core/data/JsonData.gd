class_name JsonData
extends RefCounted
## JSON 파일 로더. 실패 시 null을 반환하고 오류를 기록한다.
## 주의: Godot JSON은 모든 숫자를 float로 읽는다. 정수가 필요한 곳은 int()로 변환할 것.


static func load_file(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		push_error("JsonData: file not found: %s" % path)
		return null
	var json := JSON.new()
	var err := json.parse(FileAccess.get_file_as_string(path))
	if err != OK:
		push_error("JsonData: parse error in %s (line %d): %s" % [path, json.get_error_line(), json.get_error_message()])
		return null
	return json.data
