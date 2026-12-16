class_name TestCase
extends RefCounted
## 경량 테스트 베이스. test_ 로 시작하는 메서드가 자동 실행된다.

var _failures: PackedStringArray = PackedStringArray()
var _assertions: int = 0
var _current: String = ""


func before_each() -> void:
	pass


func assert_true(cond: bool, msg: String = "") -> void:
	_assertions += 1
	if not cond:
		_fail("expected true. " + msg)


func assert_false(cond: bool, msg: String = "") -> void:
	_assertions += 1
	if cond:
		_fail("expected false. " + msg)


func assert_eq(actual: Variant, expected: Variant, msg: String = "") -> void:
	_assertions += 1
	var numeric := [TYPE_INT, TYPE_FLOAT]
	var comparable := typeof(actual) == typeof(expected) or (numeric.has(typeof(actual)) and numeric.has(typeof(expected)))
	if not comparable or actual != expected:
		_fail("expected <%s> but got <%s>. %s" % [str(expected), str(actual), msg])


func assert_near(actual: float, expected: float, eps: float = 0.0001, msg: String = "") -> void:
	_assertions += 1
	if absf(actual - expected) > eps:
		_fail("expected %f ± %f but got %f. %s" % [expected, eps, actual, msg])


func assert_empty(list: Variant, msg: String = "") -> void:
	_assertions += 1
	if list.size() != 0:
		_fail("expected empty but got %d items: %s. %s" % [list.size(), str(list), msg])


func _fail(message: String) -> void:
	_failures.append("%s: %s" % [_current, message])
