extends TestCase
## src/ 아래 모든 GDScript 가 컴파일되는지 확인 (씬에서만 쓰이는 스크립트의 오류도 잡기 위함).


func test_all_src_scripts_compile() -> void:
	var files := _collect("res://src")
	assert_true(files.size() > 10, "found %d scripts" % files.size())
	for path in files:
		var script: GDScript = load(path)
		assert_true(script != null and script.can_instantiate(), "compile failed: " + path)


func _collect(dir_path: String) -> PackedStringArray:
	var out := PackedStringArray()
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	for f in dir.get_files():
		if f.ends_with(".gd"):
			out.append(dir_path + "/" + f)
	for d in dir.get_directories():
		out.append_array(_collect(dir_path + "/" + d))
	return out
