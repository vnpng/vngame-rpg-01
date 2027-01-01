class_name MinimapView
extends Control

signal map_clicked(world_pos: Vector2)

const THEME_SCRIPT = preload("res://scripts/ui/ui_theme.gd")

var world: Node2D = null
var large_mode: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	clip_contents = true

func _process(_delta: float) -> void:
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and world != null and size.x > 1.0 and size.y > 1.0:
			var norm := Vector2(clampf(mb.position.x / size.x, 0.0, 1.0), clampf(mb.position.y / size.y, 0.0, 1.0))
			emit_signal("map_clicked", norm * (world.get("MAP_SIZE") as Vector2))
			accept_event()

func _map_pt(wp: Vector2) -> Vector2:
	var ms: Vector2 = world.get("MAP_SIZE")
	return Vector2(wp.x / ms.x * size.x, wp.y / ms.y * size.y)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.08, 0.10, 0.13, 0.96))
	if world == null or not is_instance_valid(world):
		return
	var ms: Vector2 = world.get("MAP_SIZE")
	# Region blocks.
	for item in [
		[Rect2(700, 3150, 700, 560), Color(0.18, 0.38, 0.38, 0.55), "缝补站", Vector2(1050, 3390)],
		[Rect2(4200, 1750, 950, 620), Color(0.42, 0.20, 0.16, 0.55), "赤锈营地", Vector2(4650, 2040)],
		[Rect2(4700, 560, 1000, 756), Color(0.20, 0.30, 0.40, 0.62), "装配医院", Vector2(5200, 930)],
	]:
		var r: Rect2 = item[0]
		var rr := Rect2(_map_pt(r.position), Vector2(r.size.x / ms.x * size.x, r.size.y / ms.y * size.y))
		draw_rect(rr, item[1])

	# Roads faint lines.
	draw_polyline(PackedVector2Array([_map_pt(Vector2(1080, 3440)), _map_pt(Vector2(2850, 2750)), _map_pt(Vector2(4660, 2440)), _map_pt(Vector2(5200, 1330))]), Color(0.45, 0.45, 0.42, 0.55), 2.0, true)

	# Explored patches on small minimap.
	if not large_mode:
		for key in (world.get("explored") as Dictionary).keys():
			var parts := str(key).split(",")
			if parts.size() == 2:
				var cx := float(parts[0]) * 120.0
				var cy := float(parts[1]) * 120.0
				var p0 := _map_pt(Vector2(cx, cy))
				var pw := 120.0 / ms.x * size.x + 1.0
				var ph := 120.0 / ms.y * size.y + 1.0
				draw_rect(Rect2(p0, Vector2(pw, ph)), Color(0.28, 0.33, 0.36, 0.42))

	# Walls and key landmarks.
	for r in world.get("walls"):
		var rect: Rect2 = r
		if rect.position.x < 0 or rect.end.x > ms.x:
			continue
		var p := _map_pt(rect.position)
		var ws := Vector2(maxf(1.2, rect.size.x / ms.x * size.x), maxf(1.2, rect.size.y / ms.y * size.y))
		draw_rect(Rect2(p, ws), Color(0.55, 0.60, 0.64, 0.65))

	var quest_obj: Dictionary = world.get("quest").call("current_objective")
	for obj in world.get("interactables"):
		var kind := str(obj.get("kind", ""))
		var p := _map_pt(obj["pos"])
		if kind == "beacon":
			var active := bool(world.get("quest").world_flags.get("beacons_active", {}).get(str(obj.get("beacon_id", "")), false))
			draw_circle(p, 3.4 if large_mode else 2.4, Color(0.3, 0.95, 0.8) if active else Color(0.45, 0.5, 0.55))
		elif kind == "assembly":
			draw_rect(Rect2(p - Vector2(2.5, 2.5), Vector2(5, 5)), Color(0.30, 0.85, 0.95))

	# Actors.
	var explored: Dictionary = world.get("explored")
	for u in world.get("actors"):
		if u == null or not is_instance_valid(u) or u.call("is_dead"):
			continue
		var wp: Vector2 = u.get("position")
		var key := "%d,%d" % [int(wp.x / 120.0), int(wp.y / 120.0)]
		var team := str(u.get("team"))
		var p := _map_pt(wp)
		if team == "squad":
			draw_circle(p, 3.5 if large_mode else 2.6, Color(0.35, 0.95, 0.88))
		elif team in ["bandit", "hospital"]:
			if large_mode or explored.has(key):
				draw_circle(p, 2.8 if large_mode else 2.0, Color(0.96, 0.32, 0.30))
		elif team == "civilian" and large_mode:
			draw_circle(p, 2.4, Color(0.95, 0.80, 0.36))

	# Objective diamond (always visible so player never gets lost).
	var obj_p := _map_pt(quest_obj.get("pos", Vector2(1050, 3400)))
	var d := 5.5 if large_mode else 4.5
	var diamond := PackedVector2Array([obj_p + Vector2(0, -d), obj_p + Vector2(d, 0), obj_p + Vector2(0, d), obj_p + Vector2(-d, 0), obj_p + Vector2(0, -d)])
	draw_colored_polygon(diamond, THEME_SCRIPT.WARN)

	# Selected unit marker.
	var sel: Variant = world.call("get_selected_actor")
	if sel != null:
		draw_arc(_map_pt(sel.get("position")), 5.0, 0, TAU, 20, Color.WHITE, 1.5, true)

	if large_mode:
		var f := THEME_SCRIPT.font()
		for item in [[Vector2(1050, 3390), "缝补站"], [Vector2(2850, 2820), "废料旷野"], [Vector2(4650, 2040), "赤锈营地"], [Vector2(5200, 930), "装配医院"]]:
			var tp := _map_pt(item[0]) + Vector2(-45, -12)
			draw_string(f, tp, str(item[1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.95, 0.95, 0.9))
		draw_string(f, Vector2(12, size.y - 12), "左键点击地图：命令当前角色自动寻路到该点   ◆ 金色菱形 = 当前主线目标", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.72, 0.88, 0.90))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.35, 0.55, 0.58), false, 1.5)
