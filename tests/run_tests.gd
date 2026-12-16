extends SceneTree
## 헤드리스 테스트 러너.
## 실행: godot --headless --path . -s tests/run_tests.gd
## 종료 코드: 0 = 전체 통과, 1 = 실패 있음.

const TEST_DIR := "res://tests/unit"


func _initialize() -> void:
	var total := 0
	var failed := 0
	var files := _find_tests(TEST_DIR)
	print("Running %d test files" % files.size())
	for path in files:
		var script: GDScript = load(path)
		if script == null:
			printerr("FAIL could not load %s" % path)
			failed += 1
			continue
		var suite: TestCase = script.new()
		print("• %s" % path.get_file())
		for method in suite.get_method_list():
			var name: String = method.name
			if not name.begins_with("test_"):
				continue
			total += 1
			suite._failures = PackedStringArray()
			suite._assertions = 0
			suite._current = name
			suite.before_each()
			suite.call(name)
			if suite._assertions == 0:
				suite._failures.append("%s: no assertions ran (crashed?)" % name)
			if suite._failures.is_empty():
				print("    PASS %s" % name)
			else:
				failed += 1
				for f in suite._failures:
					printerr("    FAIL %s" % f)
	print("\n%d tests, %d passed, %d failed" % [total, total - failed, failed])
	quit(1 if failed > 0 else 0)


func _find_tests(dir_path: String) -> PackedStringArray:
	var out := PackedStringArray()
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	for f in dir.get_files():
		if f.begins_with("test_") and f.ends_with(".gd"):
			out.append(dir_path + "/" + f)
	out.sort()
	return out
