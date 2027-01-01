class_name UITheme
extends RefCounted

const BG_DEEP := Color(0.07, 0.09, 0.12, 0.96)
const BG_PANEL := Color(0.105, 0.13, 0.17, 0.95)
const BG_CARD := Color(0.14, 0.175, 0.22, 0.96)
const BG_INPUT := Color(0.08, 0.105, 0.14, 0.98)
const BORDER := Color(0.25, 0.32, 0.39, 0.95)
const BORDER_BRIGHT := Color(0.36, 0.56, 0.62, 0.95)
const TEXT := Color(0.90, 0.93, 0.95)
const TEXT_DIM := Color(0.66, 0.72, 0.78)
const ORANGE := Color(0.92, 0.53, 0.27)
const CYAN := Color(0.31, 0.82, 0.78)
const GOOD := Color(0.42, 0.86, 0.56)
const WARN := Color(0.96, 0.75, 0.30)
const BAD := Color(0.94, 0.36, 0.40)

const FONT_PATH := "res://assets/fonts/NotoSansCJK-Regular.ttc"
static var _font: Font = null

static func font() -> Font:
	if _font == null and ResourceLoader.exists(FONT_PATH):
		_font = ResourceLoader.load(FONT_PATH) as Font
	return _font if _font != null else ThemeDB.fallback_font

static func box_style(bg: Color, border: Color = BORDER, radius: int = 6, border_w: int = 1, pad_x: int = 8, pad_y: int = 5) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.border_width_left = border_w
	s.border_width_right = border_w
	s.border_width_top = border_w
	s.border_width_bottom = border_w
	s.corner_radius_top_left = radius
	s.corner_radius_top_right = radius
	s.corner_radius_bottom_left = radius
	s.corner_radius_bottom_right = radius
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	s.anti_aliasing = true
	return s

static func _empty_style() -> StyleBoxEmpty:
	return StyleBoxEmpty.new()

static func build_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font()
	t.default_font_size = 14

	t.set_stylebox("panel", "PanelContainer", box_style(BG_PANEL, BORDER, 8, 1, 10, 8))
	t.set_stylebox("panel", "Panel", box_style(BG_PANEL, BORDER, 8, 1, 8, 6))

	var bn := box_style(BG_CARD, BORDER, 5, 1, 9, 5)
	var bh := box_style(Color(0.19, 0.25, 0.31, 0.98), CYAN.darkened(0.1), 5, 1, 9, 5)
	var bp := box_style(Color(0.23, 0.34, 0.38, 1.0), CYAN, 5, 1, 9, 5)
	var bf := box_style(Color(0.16, 0.22, 0.27, 1.0), CYAN.darkened(0.2), 5, 2, 9, 5)
	var bd := box_style(Color(0.10, 0.12, 0.15, 0.85), Color(0.20, 0.23, 0.27, 0.8), 5, 1, 9, 5)
	for cls in ["Button", "OptionButton"]:
		t.set_stylebox("normal", cls, bn)
		t.set_stylebox("hover", cls, bh)
		t.set_stylebox("pressed", cls, bp)
		t.set_stylebox("focus", cls, bf)
		t.set_stylebox("disabled", cls, bd)
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_hover_color", cls, Color.WHITE)
		t.set_color("font_pressed_color", cls, Color.WHITE)
		t.set_color("font_focus_color", cls, Color.WHITE)
		t.set_color("font_disabled_color", cls, TEXT_DIM.darkened(0.35))

	t.set_stylebox("panel", "ScrollContainer", _empty_style())
	t.set_stylebox("background", "ProgressBar", box_style(Color(0.06, 0.08, 0.10), BORDER, 3, 1, 0, 0))
	t.set_stylebox("fill", "ProgressBar", box_style(CYAN, CYAN, 3, 0, 0, 0))
	t.set_color("font_color", "ProgressBar", TEXT)
	t.set_color("font_outline_color", "ProgressBar", Color(0.04, 0.05, 0.06, 0.9))
	t.set_constant("outline_size", "ProgressBar", 3)

	t.set_color("font_color", "Label", TEXT)
	t.set_stylebox("normal", "LineEdit", box_style(BG_INPUT, BORDER_BRIGHT, 5, 1, 8, 6))
	t.set_stylebox("focus", "LineEdit", box_style(BG_INPUT, CYAN, 5, 2, 8, 6))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_stylebox("panel", "PopupMenu", box_style(BG_DEEP, BORDER_BRIGHT, 6, 1, 4, 4))
	t.set_color("font_color", "PopupMenu", TEXT)
	return t

static func make_label(text: String, font_size: int = 14, color: Color = TEXT, wrap: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func make_button(text: String, node_name: String = "", min_h: float = 32.0, kind: String = "normal") -> Button:
	var b := Button.new()
	b.text = text
	if node_name != "":
		b.name = node_name
	b.custom_minimum_size = Vector2(0, min_h)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", font())
	b.add_theme_font_size_override("font_size", 13)
	b.focus_mode = Control.FOCUS_ALL
	match kind:
		"accent":
			b.add_theme_stylebox_override("normal", box_style(Color(0.12, 0.29, 0.30, 0.98), CYAN.darkened(0.1), 5, 1, 9, 5))
			b.add_theme_stylebox_override("hover", box_style(Color(0.17, 0.40, 0.40, 1.0), CYAN, 5, 1, 9, 5))
			b.add_theme_color_override("font_color", CYAN.lightened(0.35))
		"orange":
			b.add_theme_stylebox_override("normal", box_style(Color(0.31, 0.18, 0.11, 0.98), ORANGE.darkened(0.15), 5, 1, 9, 5))
			b.add_theme_stylebox_override("hover", box_style(Color(0.45, 0.24, 0.13, 1.0), ORANGE, 5, 1, 9, 5))
			b.add_theme_color_override("font_color", Color(1.0, 0.82, 0.65))
		"danger":
			b.add_theme_stylebox_override("normal", box_style(Color(0.30, 0.12, 0.15, 0.98), BAD.darkened(0.2), 5, 1, 9, 5))
			b.add_theme_color_override("font_color", Color(1.0, 0.76, 0.76))
		"flat":
			b.add_theme_stylebox_override("normal", box_style(Color(0.13, 0.16, 0.20, 0.85), Color(0.20, 0.25, 0.30, 0.8), 4, 1, 7, 4))
	return b

static func make_card(accent: Color = BORDER, pad: int = 8) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box_style(BG_CARD, accent, 6, 1, pad, pad - 1))
	return p

static func ratio_color(r: float) -> Color:
	if r <= 0.0:
		return BAD
	if r < 0.3:
		return Color(0.95, 0.32, 0.34)
	if r < 0.6:
		return WARN
	return GOOD

static func material_label(mat: String) -> String:
	match mat:
		"flesh":
			return "血肉"
		"metal":
			return "金属义体"
		"synthetic":
			return "合成实验"
	return mat

static func mods_text(mods: Dictionary) -> String:
	var names := {
		"accuracy": "命中",
		"evasion": "闪避",
		"speed_pct": "移速",
		"melee_damage_pct": "近战伤害",
		"ranged_damage_pct": "远程伤害",
		"carry_bonus": "负重",
		"crit_chance": "暴击率",
		"torso_armor_bonus": "全身护甲",
	}
	var parts_txt: Array[String] = []
	for k in mods.keys():
		if not names.has(k):
			continue
		var v := float(mods[k])
		var label := str(names[k])
		if k in ["speed_pct", "melee_damage_pct", "ranged_damage_pct"]:
			parts_txt.append("%s %+.0f%%" % [label, v * 100.0])
		elif k == "carry_bonus":
			parts_txt.append("%s %+.0fkg" % [label, v])
		else:
			parts_txt.append("%s %+.0f" % [label, v])
	return "，".join(parts_txt)
