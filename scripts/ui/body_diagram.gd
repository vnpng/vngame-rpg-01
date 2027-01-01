class_name BodyDiagram
extends Control

signal slot_selected(slot: String)

const THEME_SCRIPT = preload("res://scripts/ui/ui_theme.gd")

var body: Node = null
var selected_slot: String = "torso"
var interactive: bool = true

const REGION_ORDER: Array[String] = ["core", "head", "left_arm", "right_arm", "left_leg", "right_leg", "torso"]

func _ready() -> void:
	custom_minimum_size = Vector2(156, 166)
	mouse_filter = Control.MOUSE_FILTER_STOP if interactive else Control.MOUSE_FILTER_IGNORE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if interactive else Control.CURSOR_ARROW

func set_body(b: Node) -> void:
	body = b
	queue_redraw()

func select_slot(slot: String) -> void:
	selected_slot = slot
	queue_redraw()

func _scale_factor() -> float:
	var w := maxf(size.x, custom_minimum_size.x)
	var h := maxf(size.y, custom_minimum_size.y)
	return minf(w / 160.0, h / 180.0)

func _origin() -> Vector2:
	var k := _scale_factor()
	return Vector2((size.x - 160.0 * k) * 0.5, (size.y - 180.0 * k) * 0.5)

func _logical_rect(slot: String) -> Rect2:
	match slot:
		"head":
			return Rect2(63, 6, 34, 30)
		"torso":
			return Rect2(50, 40, 60, 58)
		"left_arm":
			return Rect2(24, 40, 24, 64)
		"right_arm":
			return Rect2(112, 40, 24, 64)
		"left_leg":
			return Rect2(50, 104, 26, 64)
		"right_leg":
			return Rect2(84, 104, 26, 64)
		"core":
			return Rect2(65, 59, 30, 25)
	return Rect2()

func slot_center(slot: String) -> Vector2:
	var k := _scale_factor()
	var logical_center := Vector2(80, 49) if slot == "torso" else _logical_rect(slot).get_center()
	if slot == "core":
		logical_center = Vector2(80, 71.5)
	return _origin() + logical_center * k

func slot_at_point(point: Vector2) -> String:
	if size.x <= 1.0:
		return ""
	var k := _scale_factor()
	var local := (point - _origin()) / k
	for s in REGION_ORDER:
		if _logical_rect(s).has_point(local):
			return s
	return ""

func click_at(point: Vector2) -> void:
	var s := slot_at_point(point)
	if s != "" and interactive:
		selected_slot = s
		emit_signal("slot_selected", s)
		queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			click_at(mb.position)
			accept_event()

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var k := _scale_factor()
	draw_set_transform(_origin(), 0.0, Vector2(k, k))
	var f := THEME_SCRIPT.font()
	var labels := {"head": "头", "torso": "躯干", "left_arm": "左臂", "right_arm": "右臂", "left_leg": "左腿", "right_leg": "右腿", "core": "核"}

	# Subtle blueprint back glow.
	draw_circle(Vector2(80, 90), 76, Color(0.12, 0.22, 0.27, 0.45))

	for slot in ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg", "core"]:
		var r := _logical_rect(slot)
		var ratio := 0.0
		var col := Color(0.4, 0.45, 0.5)
		var empty := true
		var destroyed := true
		var bleed := 0.0
		if body != null and is_instance_valid(body) and body.has_method("slot_info"):
			var info: Dictionary = body.slot_info(slot)
			empty = bool(info.get("empty", true))
			destroyed = bool(info.get("destroyed", true))
			ratio = float(info.get("ratio", 0.0))
			bleed = float(info.get("bleed", 0.0))
			if not empty:
				var c_arr: Array = info.get("color", [0.6, 0.6, 0.6])
				col = Color(float(c_arr[0]), float(c_arr[1]), float(c_arr[2])).lerp(THEME_SCRIPT.ratio_color(ratio), 0.42)
		if slot == "core" and not empty:
			var hex := PackedVector2Array()
			var ctr := r.get_center()
			for i in range(6):
				var a := TAU * float(i) / 6.0
				hex.append(ctr + Vector2(cos(a) * 14.0, sin(a) * 12.0))
			var hc := Color(0.25, 0.9, 0.85).lerp(Color(0.9, 0.25, 0.32), 1.0 - ratio)
			draw_colored_polygon(hex, hc.darkened(0.35))
			draw_polyline(hex + PackedVector2Array([hex[0]]), THEME_SCRIPT.CYAN if selected_slot != "core" else THEME_SCRIPT.WARN, 2.0, true)
			draw_circle(ctr, 4.0 + ratio * 2.0, hc)
		else:
			draw_rect(r, Color(0.08, 0.10, 0.13, 0.95))
			if not empty:
				var fill_h := (r.size.y - 4.0) * ratio
				var fr := Rect2(r.position + Vector2(2, r.size.y - 2.0 - fill_h), Vector2(r.size.x - 4.0, fill_h))
				draw_rect(fr, col)
				if destroyed:
					draw_line(r.position + Vector2(3, 3), r.end - Vector2(3, 3), THEME_SCRIPT.BAD, 2.4, true)
					draw_line(Vector2(r.end.x - 3, r.position.y + 3), Vector2(r.position.x + 3, r.end.y - 3), THEME_SCRIPT.BAD, 2.4, true)
			elif empty:
				# Dashed empty socket border.
				for i in range(4):
					draw_line(r.position + Vector2(i * 6, 0), r.position + Vector2(i * 6 + 3, 0), Color(0.5, 0.55, 0.6), 1.2)
			var border_col := THEME_SCRIPT.WARN if selected_slot == slot else (THEME_SCRIPT.BAD if destroyed and not empty else Color(0.45, 0.55, 0.62))
			draw_rect(r, border_col, false, 2.4 if selected_slot == slot else 1.5)
			if bleed >= 1.0:
				draw_circle(Vector2(r.end.x - 3, r.position.y + 4), 3.0, THEME_SCRIPT.BAD)
		var lbl := str(labels.get(slot, slot))
		var fs := 10 if slot == "torso" else 11
		var lp := Vector2(r.position.x, r.get_center().y + 4) + Vector2(0, 0)
		draw_string(f, lp + Vector2(1, 1), lbl, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, Color(0, 0, 0, 0.85))
		draw_string(f, lp, lbl, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, Color(0.97, 0.98, 1.0))

	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
