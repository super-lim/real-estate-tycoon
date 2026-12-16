extends Node
## 로컬 저장 (user://save/<slot>.json) + 직전 정상 저장본 .bak
## 웹 빌드에서 user:// 는 브라우저 IndexedDB 에 저장된다.
## 명령줄 `-- --save-slot=이름` 으로 슬롯 변경 (테스트·스크린샷용).

const SAVE_DIR := "user://save"

var slot := "slot_0"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--save-slot="):
			slot = a.substr("--save-slot=".length())
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)


func path() -> String:
	return "%s/%s.json" % [SAVE_DIR, slot]


func has_save() -> bool:
	return FileAccess.file_exists(path()) or FileAccess.file_exists(path() + ".bak")


## 저장 순서: 기존 본 파일을 .bak 으로 복사 → 본 파일에 새 내용 기록.
## 본 파일이 기록 중 손상되어도 load_state 가 .bak 으로 복구한다.
## (이름 변경 방식은 웹 빌드에서 IndexedDB 동기화가 되지 않아 사용하지 않는다 — 파일을 닫을 때만 동기화됨)
func save_state(state: PlayerState, now: int) -> bool:
	if FileAccess.file_exists(path()):
		var previous := FileAccess.get_file_as_string(path())
		if SaveCodec.decode(previous).ok:
			_write(path() + ".bak", previous)
	return _write(path(), SaveCodec.encode(state, now))


func _write(file_path: String, text: String) -> bool:
	var f := FileAccess.open(file_path, FileAccess.WRITE)
	if f == null:
		push_error("SaveService: cannot write %s (%s)" % [file_path, error_string(FileAccess.get_open_error())])
		return false
	f.store_string(text)
	f.close()
	return true


## 본 파일 → 실패 시 백업 순서로 불러온다. 둘 다 없거나 손상되면 null.
func load_state() -> PlayerState:
	for p in [path(), path() + ".bak"]:
		if not FileAccess.file_exists(p):
			continue
		var r := SaveCodec.decode(FileAccess.get_file_as_string(p))
		if r.ok:
			return r.state
		push_warning("SaveService: %s unreadable (%s)" % [p, r.error])
	return null


func delete_save() -> void:
	for p in [path(), path() + ".bak", path() + ".tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
