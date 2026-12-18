class_name ConfirmModal
extends ModalPanel
## 되돌릴 수 없는 행동(매각·재건축 등) 전 확인 창.
## ask(제목, 설명 줄들, 확인 버튼 글자, 확인 시 실행할 Callable)

var _lines: PackedStringArray = []
var _ok_text := "확인"
var _on_ok: Callable


func _ready() -> void:
	width = 400
	super._ready()


func ask(p_title: String, lines: PackedStringArray, ok_text: String, on_ok: Callable) -> void:
	title_text = p_title
	_lines = lines
	_ok_text = ok_text
	_on_ok = on_ok
	open()


func _build() -> void:
	for l in _lines:
		label(l, "ErrorLabel" if l.begins_with("⚠") else "")
	button(_ok_text, _confirm)
	button("취소", close, false)


func _confirm() -> void:
	close()
	if _on_ok.is_valid():
		_on_ok.call()
