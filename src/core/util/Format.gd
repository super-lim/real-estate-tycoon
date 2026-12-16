class_name Format
extends RefCounted
## 숫자·화폐 표기 유틸리티 (한국어 기본).


## 1234567 -> "1,234,567"
static func thousands(value: int) -> String:
	var negative := value < 0
	var digits := str(absi(value))
	var out := ""
	var count := 0
	for i in range(digits.length() - 1, -1, -1):
		out = digits[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return ("-" if negative else "") + out


## 한국식 축약: 9,999 이하는 그대로, 만/억/조 단위는 소수 둘째 자리까지 (불필요한 0 제거).
## 12500 -> "1.25만", 120000000 -> "1.2억"
static func money_short(value: int) -> String:
	var negative := value < 0
	var v := absi(value)
	var text := ""
	if v < 10_000:
		text = thousands(v)
	elif v < 100_000_000:
		text = _trim(v / 10_000.0) + "만"
	elif v < 1_000_000_000_000:
		text = _trim(v / 100_000_000.0) + "억"
	else:
		text = _trim(v / 1_000_000_000_000.0) + "조"
	return ("-" if negative else "") + text


static func _trim(x: float) -> String:
	var s := "%.2f" % (floorf(x * 100.0) / 100.0)
	while s.ends_with("0"):
		s = s.substr(0, s.length() - 1)
	if s.ends_with("."):
		s = s.substr(0, s.length() - 1)
	return s


## 초 -> "1시간 5분", "45초"
static func duration(seconds: int) -> String:
	seconds = maxi(seconds, 0)
	var h := seconds / 3600
	var m := (seconds % 3600) / 60
	var s := seconds % 60
	if h > 0:
		return "%d시간 %d분" % [h, m] if m > 0 else "%d시간" % h
	if m > 0:
		return "%d분 %d초" % [m, s] if s > 0 else "%d분" % m
	return "%d초" % s
