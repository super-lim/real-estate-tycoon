class_name AppTheme
extends RefCounted
## 앱 공통 Theme 를 코드로 생성 (토큰 → Godot Theme). 7단계에서 .tres 로 고도화 가능.

const FONT_REGULAR := preload("res://assets/fonts/pretendard/Pretendard-Regular.otf")
const FONT_SEMIBOLD := preload("res://assets/fonts/pretendard/Pretendard-SemiBold.otf")
const FONT_BOLD := preload("res://assets/fonts/pretendard/Pretendard-Bold.otf")

static var _theme: Theme


static func get_theme() -> Theme:
	if _theme == null:
		_theme = _build()
	return _theme


static func panel_style(color: Color = UiTokens.BG_BASE, alpha: float = UiTokens.PANEL_ALPHA, radius: int = UiTokens.RADIUS_CARD) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(color, alpha)
	sb.set_corner_radius_all(radius)
	sb.border_color = Color(UiTokens.LINE, 0.8)
	sb.set_border_width_all(1)
	sb.content_margin_left = UiTokens.SPACE_4
	sb.content_margin_right = UiTokens.SPACE_4
	sb.content_margin_top = UiTokens.SPACE_3
	sb.content_margin_bottom = UiTokens.SPACE_3
	return sb


static func _build() -> Theme:
	var t := Theme.new()
	t.default_font = FONT_REGULAR
	t.default_font_size = UiTokens.FONT_BODY
	t.set_color("font_color", "Label", UiTokens.TEXT_PRIMARY)
	t.set_stylebox("panel", "PanelContainer", panel_style())

	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := panel_style(UiTokens.BG_ELEVATED, 1.0, UiTokens.RADIUS_BUTTON)
		sb.content_margin_top = UiTokens.SPACE_2
		sb.content_margin_bottom = UiTokens.SPACE_2
		match state:
			"hover":
				sb.bg_color = UiTokens.BG_ELEVATED.lightened(0.1)
			"pressed":
				sb.bg_color = UiTokens.BRAND
			"disabled":
				sb.bg_color = Color(UiTokens.BG_SURFACE, 0.6)
			"focus":
				sb.draw_center = false
				sb.border_color = UiTokens.BRAND
				sb.set_border_width_all(2)
		t.set_stylebox(state, "Button", sb)
	t.set_font("font", "Button", FONT_SEMIBOLD)
	t.set_font_size("font_size", "Button", 15)
	t.set_color("font_color", "Button", UiTokens.TEXT_PRIMARY)
	t.set_color("font_hover_color", "Button", UiTokens.TEXT_PRIMARY)
	t.set_color("font_pressed_color", "Button", UiTokens.TEXT_PRIMARY)

	# 타이포그래피 변형 (Label.theme_type_variation 으로 사용)
	_label_variation(t, "TitleLabel", FONT_BOLD, UiTokens.FONT_TITLE, UiTokens.TEXT_PRIMARY)
	_label_variation(t, "CaptionLabel", FONT_REGULAR, UiTokens.FONT_CAPTION, UiTokens.TEXT_SECONDARY)
	_label_variation(t, "MoneyLabel", FONT_BOLD, UiTokens.FONT_BODY + 2, UiTokens.MONEY)
	return t


static func _label_variation(t: Theme, name: String, font: Font, size: int, color: Color) -> void:
	t.set_type_variation(name, "Label")
	t.set_font("font", name, font)
	t.set_font_size("font_size", name, size)
	t.set_color("font_color", name, color)
