class_name WorldCanvas
extends Node2D

const FONT_PATH := "res://assets/fonts/NotoSansCJK-Regular.ttc"
static var _font: Font = null
static var _tex_cache: Dictionary = {}

var world: Node2D = null
var mode: String = "backdrop"

func _ready() -> void:
	if _font == null and ResourceLoader.exists(FONT_PATH):
		_font = ResourceLoader.load(FONT_PATH) as Font

func _process(_delta: float) -> void:
	queue_redraw()

func _font_obj() -> Font:
	return _font if _font != null else ThemeDB.fallback_font

func _tex(key: String) -> Texture2D:
	if _tex_cache.has(key):
		return _tex_cache[key]
	var path := "res://assets/textures/props/" + key + ".png"
	if ResourceLoader.exists(path):
		var t := ResourceLoader.load(path) as Texture2D
		_tex_cache[key] = t
		return t
	return null

func _draw() -> void:
	if world == null or not is_instance_valid(world):
		return
	match mode:
		"backdrop":
			_draw_backdrop()
		"props":
			_draw_props()
		"fx":
			_draw_fx()

func _draw_backdrop() -> void:
	var ms: Vector2 = world.get("MAP_SIZE")
	draw_rect(Rect2(Vector2(-200, -200), ms + Vector2(400, 400)), Color(0.16, 0.14, 0.13))
	draw_rect(Rect2(Vector2.ZERO, ms), Color(0.30, 0.25, 0.20))
	# Ground variation patches precomputed at build time.
	for p in world.get("ground_patches"):
		draw_circle(p["pos"], float(p["r"]), Color(p["c"]))

	# Regional ground fields.
	_draw_zone_floor(Vector2(1050, 3400), Vector2(720, 580), Color(0.24, 0.29, 0.31), Color(0.32, 0.80, 0.76, 0.35))
	_draw_zone_floor(Vector2(4650, 2050), Vector2(980, 650), Color(0.31, 0.22, 0.19), Color(0.85, 0.30, 0.20, 0.32))
	_draw_zone_floor(Vector2(5200, 920), Vector2(1040, 780), Color(0.30, 0.33, 0.36), Color(0.45, 0.86, 0.95, 0.34))

	# Roads: warm broken asphalt bands linking all four zones.
	var roads := [
		PackedVector2Array([Vector2(1080, 3440), Vector2(2350, 2920), Vector2(3100, 2650), Vector2(4660, 2440), Vector2(5200, 1340)]),
		PackedVector2Array([Vector2(1100, 3400), Vector2(1250, 2500), Vector2(2350, 2450), Vector2(3100, 2650)]),
		PackedVector2Array([Vector2(2750, 2720), Vector2(3350, 3650)]),
		PackedVector2Array([Vector2(4660, 2440), Vector2(4650, 2050)]),
	]
	for r in roads:
		draw_polyline(r, Color(0.18, 0.19, 0.20, 0.95), 92.0, true)
		draw_polyline(r, Color(0.28, 0.28, 0.27, 1.0), 78.0, true)
		_draw_dashed_polyline(r, Color(0.75, 0.65, 0.35, 0.55))
		# Road center line
		if r.size() >= 2:
			for i in range(r.size() - 1):
				var seg_len: float = (r[i] as Vector2).distance_to(r[i + 1] as Vector2)
				var dash_count := int(seg_len / 48.0)
				for j in range(dash_count):
					if j % 2 == 0:
						var t_start := float(j) / float(dash_count)
						var t_end := float(j + 1) / float(dash_count)
						var p1: Vector2 = (r[i] as Vector2).lerp(r[i + 1] as Vector2, t_start)
						var p2: Vector2 = (r[i] as Vector2).lerp(r[i + 1] as Vector2, t_end)
						draw_line(p1, p2, Color(0.85, 0.75, 0.40, 0.7), 2.0, true)

	# Concrete pad grid on station, hazard tiles in hospital.
	_draw_floor_grid(Rect2(710, 3160, 680, 540), 64.0, Color(0.22, 0.28, 0.30, 0.55), "tile_05")
	_draw_floor_grid(Rect2(4710, 570, 980, 700), 64.0, Color(0.48, 0.72, 0.82, 0.38), "tile_09")
	_draw_floor_grid(Rect2(4210, 1760, 930, 600), 80.0, Color(0.52, 0.30, 0.20, 0.32), "tile_13")

	# Acid pools.
	for rect in world.get("acid_pools"):
		draw_rect(rect, Color(0.30, 0.46, 0.18, 0.85))
		draw_rect(rect.grow(-8), Color(0.42, 0.66, 0.20, 0.75))
		var center: Vector2 = rect.get_center()
		for i in range(5):
			var off := Vector2(sin(float(i) * 2.1 + Time.get_ticks_msec() * 0.0015) * rect.size.x * 0.3, cos(float(i) * 1.7) * rect.size.y * 0.25)
			draw_circle(center + off, 4.0 + float(i % 3) * 2.0, Color(0.72, 0.95, 0.32, 0.45))

	# Region stencils on the ground.
	var f := _font_obj()
	_draw_ground_label("缝 补 站", Vector2(1050, 3188), 34, Color(0.55, 0.95, 0.88, 0.62))
	_draw_ground_label("废 料 旷 野", Vector2(2850, 3000), 40, Color(0.85, 0.74, 0.52, 0.32))
	_draw_ground_label("赤 锈 营 地", Vector2(4650, 1778), 32, Color(1.0, 0.42, 0.30, 0.50))
	_draw_ground_label("装 配 医 院", Vector2(5200, 595), 32, Color(0.65, 0.95, 1.0, 0.58))
	_draw_ground_label("变电站", Vector2(2750, 2568), 20, Color(0.95, 0.80, 0.45, 0.65))
	_draw_ground_label("废弃诊所", Vector2(3350, 3530), 20, Color(0.85, 0.92, 0.88, 0.6))
	_draw_ground_label("旧维修棚", Vector2(2350, 2330), 20, Color(0.55, 0.9, 0.9, 0.62))

	# Safe zone boundary tint line.
	draw_arc(Vector2(1050, 3400), 620.0, -2.5, -0.45, 48, Color(0.31, 0.88, 0.80, 0.22), 3.0, true)

func _draw_zone_floor(center: Vector2, size: Vector2, fill: Color, border: Color) -> void:
	var r := Rect2(center - size * 0.5, size)
	draw_rect(r.grow(12), Color(0, 0, 0, 0.18))
	draw_rect(r, fill)
	draw_rect(r, border, false, 4.0)

func _draw_floor_grid(r: Rect2, step: float, line_col: Color, tex_key: String) -> void:
	var t := _tex(tex_key)
	var x := r.position.x
	while x < r.end.x - 1.0:
		var y := r.position.y
		while y < r.end.y - 1.0:
			var sz := Vector2(minf(step, r.end.x - x), minf(step, r.end.y - y))
			if t != null:
				draw_texture_rect(t, Rect2(Vector2(x, y), sz), false, Color(1, 1, 1, 0.16))
			draw_rect(Rect2(Vector2(x, y), sz), line_col, false, 1.0)
			y += step
		x += step

func _draw_dashed_polyline(points: PackedVector2Array, col: Color) -> void:
	for i in range(points.size() - 1):
		var a := points[i]
		var b := points[i + 1]
		var length := a.distance_to(b)
		var d := (b - a) / maxf(1.0, length)
		var pos := 0.0
		while pos < length:
			var seg_len := minf(26.0, length - pos)
			draw_line(a + d * pos, a + d * (pos + seg_len), col, 3.0, true)
			pos += 48.0


func _draw_zone_tint(rect: Rect2, color: Color) -> void:
	# Draw subtle zone tint overlay on the ground.
	draw_rect(rect, color)
func _draw_ground_label(text: String, pos: Vector2, font_size: int, col: Color) -> void:
	draw_string(_font_obj(), pos + Vector2(-160, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 320, font_size, col)

func _draw_props() -> void:
	# Decorative Kenney props precomputed on ground.
	for p in world.get("decor_props"):
		var t := _tex(str(p["tex"]))
		if t != null:
			var sz := float(p.get("size", 40.0))
			draw_texture_rect(t, Rect2(p["pos"] - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false, Color(1, 1, 1, float(p.get("alpha", 0.9))))

	# Walls and cover with bevel shadows.
	for r in world.get("walls"):
		_draw_wall(r, false)

	# Hospital gate barrier (glowing red while closed, retracted outline when open).
	var gate_r: Rect2 = world.get("_gate_rect")
	if not bool(world.get("hospital_open")):
		draw_rect(gate_r.grow(4), Color(0.95, 0.25, 0.32, 0.22))
		draw_rect(gate_r, Color(0.85, 0.22, 0.28, 0.92))
		for i in range(10):
			var gx := gate_r.position.x + float(i) * 20.0
			draw_line(Vector2(gx, gate_r.position.y), Vector2(gx + 8, gate_r.end.y), Color(1.0, 0.65, 0.3, 0.85), 3.0, true)

	# Interactables: terminals, benches, crates, salvage, beacons.
	for obj in world.get("interactables"):
		_draw_interactable(obj)

	# Ground loot bags.
	for l in world.get("ground_loot"):
		var p: Vector2 = l["pos"]
		var bob := sin(Time.get_ticks_msec() * 0.004 + float(p.x)) * 2.0
		draw_circle(p, 18.0, Color(0.95, 0.72, 0.25, 0.16))
		draw_rect(Rect2(p.x - 10, p.y - 8 + bob, 20, 16), Color(0.52, 0.38, 0.22))
		draw_rect(Rect2(p.x - 10, p.y - 8 + bob, 20, 16), Color(0.95, 0.75, 0.32), false, 1.5)
		draw_line(p + Vector2(-5, 0 + bob), p + Vector2(5, 0 + bob), Color(0.95, 0.78, 0.35), 2.0, true)
		draw_string(_font_obj(), p + Vector2(-65, -22), str(l.get("label", "战利品")), HORIZONTAL_ALIGNMENT_CENTER, 130, 11, Color(1.0, 0.86, 0.52))

func _draw_wall(r: Rect2, is_gate: bool) -> void:
	draw_rect(Rect2(r.position + Vector2(6, 8), r.size), Color(0, 0, 0, 0.32))
	var base := Color(0.24, 0.28, 0.32)
	if r.position.y > 1700 and r.position.x > 4100 and r.position.x < 5200 and r.size.y < 70 and r.position.y < 2400:
		base = Color(0.34, 0.23, 0.20)
	elif r.position.x > 4680 and r.position.y < 1330:
		base = Color(0.27, 0.34, 0.39)
	draw_rect(r, base)
	draw_rect(Rect2(r.position, Vector2(r.size.x, minf(7.0, r.size.y))), base.lightened(0.20))
	draw_rect(r, Color(0.10, 0.12, 0.14), false, 2.0)

func _draw_interactable(obj: Dictionary) -> void:
	var p: Vector2 = obj["pos"]
	var kind := str(obj["kind"])
	var used := bool(obj.get("used", false))
	var col := Color(0.35, 0.86, 0.85)
	match kind:
		"terminal":
			col = Color(0.30, 0.95, 0.85) if bool(world.get("quest").flags.get("terminal_on", false)) else Color(0.95, 0.58, 0.25)
			draw_rect(Rect2(p.x - 18, p.y - 22, 36, 38), Color(0.18, 0.24, 0.28))
			draw_rect(Rect2(p.x - 13, p.y - 17, 26, 18), col.darkened(0.25))
			draw_rect(Rect2(p.x - 11, p.y - 15, 22, 14), col)
		"assembly":
			col = Color(0.32, 0.88, 0.96)
			draw_rect(Rect2(p.x - 30, p.y - 14, 60, 28), Color(0.25, 0.30, 0.34))
			draw_rect(Rect2(p.x - 30, p.y - 14, 60, 28), col, false, 2.5)
			draw_line(p + Vector2(-18, 0), p + Vector2(18, 0), col, 3.0, true)
			draw_line(p + Vector2(0, -8), p + Vector2(0, 8), col, 3.0, true)
		"beacon":
			var active := bool(world.get("quest").world_flags.get("beacons_active", {}).get(str(obj.get("beacon_id", "")), false))
			col = Color(0.35, 0.95, 0.85) if active else Color(0.55, 0.62, 0.66)
			draw_line(p + Vector2(0, 16), p + Vector2(0, -26), Color(0.4, 0.45, 0.5), 5.0, true)
			draw_circle(p + Vector2(0, -28), 7.0, col)
			if active:
				draw_arc(p + Vector2(0, -28), 14.0 + sin(Time.get_ticks_msec() * 0.004) * 3.0, 0, TAU, 24, Color(col, 0.45), 2.0, true)
		"stash":
			col = Color(0.95, 0.76, 0.32)
			draw_rect(Rect2(p.x - 20, p.y - 14, 40, 28), Color(0.32, 0.27, 0.20))
			draw_rect(Rect2(p.x - 20, p.y - 14, 40, 28), col, false, 2.0)
		"bed":
			col = Color(0.42, 0.85, 0.62)
			draw_rect(Rect2(p.x - 24, p.y - 12, 48, 24), Color(0.26, 0.42, 0.36))
			draw_rect(Rect2(p.x - 20, p.y - 9, 13, 18), Color(0.85, 0.92, 0.88))
		"gate":
			col = Color(0.95, 0.72, 0.28)
			draw_rect(Rect2(p.x - 14, p.y - 6, 28, 22), Color(0.22, 0.25, 0.28))
			draw_circle(p + Vector2(0, 2), 5.0, col)
		"salvage":
			var cd := float(obj.get("cooldown", 0.0))
			col = Color(0.62, 0.58, 0.48) if cd <= 0.0 else Color(0.34, 0.34, 0.34)
			draw_colored_polygon(PackedVector2Array([p + Vector2(-20, 12), p + Vector2(-14, -10), p + Vector2(6, -16), p + Vector2(22, 2), p + Vector2(14, 14)]), col)
			draw_circle(p + Vector2(5, -2), 4.0, Color(0.85, 0.56, 0.24) if cd <= 0 else Color(0.2, 0.2, 0.2))
		_:
			col = Color(0.88, 0.66, 0.28) if not used else Color(0.35, 0.33, 0.30)
			draw_rect(Rect2(p.x - 16, p.y - 12, 32, 24), Color(0.28, 0.23, 0.17))
			draw_rect(Rect2(p.x - 16, p.y - 12, 32, 24), col, false, 2.0)

	# Highlight interactables close to the selected unit.
	var hero: Variant = world.call("get_selected_actor")
	if hero != null and hero.get("position").distance_to(p) < 125.0:
		draw_arc(p, 34.0, 0, TAU, 32, Color(1.0, 0.86, 0.35, 0.75), 2.0, true)
	var title := str(obj.get("title", ""))
	if title != "" and (hero == null or hero.get("position").distance_to(p) < 620.0):
		draw_string(_font_obj(), p + Vector2(-90, -34), title, HORIZONTAL_ALIGNMENT_CENTER, 180, 12, Color(0.95, 0.93, 0.82, 0.92))

func _draw_fx() -> void:
	# Tactical rings and shockwaves.
	for r in world.get("rings"):
		var ratio := clampf(float(r["ttl"]) / maxf(0.01, float(r["max_ttl"])), 0.0, 1.0)
		var rr := lerpf(float(r["start_r"]), float(r["end_r"]), 1.0 - ratio)
		draw_arc(r["pos"], rr, 0, TAU, 48, Color(r["color"], ratio), 4.0, true)

	# Boss AoE telegraphs with shrinking inner timer ring.
	for tg in world.get("telegraphs"):
		var rem := float(tg["remaining"])
		var total := maxf(0.01, float(tg["total"]))
		var p: Vector2 = tg["pos"]
		var rad := float(tg["radius"])
		draw_circle(p, rad, Color(0.95, 0.22, 0.28, 0.17))
		draw_arc(p, rad, 0, TAU, 56, Color(1.0, 0.32, 0.28, 0.92), 3.0, true)
		draw_arc(p, rad * (rem / total), 0, TAU, 48, Color(1.0, 0.72, 0.25, 0.85), 4.0, true)
		draw_string(_font_obj(), p + Vector2(-50, -rad - 8), "震荡预警 %.1f" % rem, HORIZONTAL_ALIGNMENT_CENTER, 100, 13, Color(1.0, 0.55, 0.45))

	# Shot tracers and melee slashes.
	for t in world.get("tracers"):
		var ratio := clampf(float(t["ttl"]) / maxf(0.01, float(t["max_ttl"])), 0.0, 1.0)
		draw_line(t["from"], t["to"], Color(t["color"], ratio * 0.95), float(t.get("width", 2.5)), true)

	# Particles.
	for p in world.get("particles_fx"):
		var ratio := clampf(float(p["ttl"]) / maxf(0.01, float(p["max_ttl"])), 0.0, 1.0)
		draw_circle(p["pos"], float(p["size"]) * (0.4 + ratio * 0.6), Color(p["color"], ratio))

	# Movement target marker and path dots for selected unit.
	var hero: Variant = world.call("get_selected_actor")
	if hero != null and not hero.call("is_dead"):
		if bool(hero.get("has_move_order")):
			var mt: Vector2 = hero.get("move_target")
			draw_arc(mt, 10.0, 0, TAU, 20, Color(0.32, 0.92, 0.88, 0.85), 2.0, true)
			draw_line(mt + Vector2(-6, 0), mt + Vector2(6, 0), Color(0.32, 0.92, 0.88), 1.5, true)
			draw_line(mt + Vector2(0, -6), mt + Vector2(0, 6), Color(0.32, 0.92, 0.88), 1.5, true)
		var path: PackedVector2Array = hero.get("path_points")
		var idx := int(hero.get("path_index"))
		for i in range(idx, path.size()):
			draw_circle(path[i], 3.0, Color(0.35, 0.95, 0.90, 0.35))

	# Manual attack line to ordered target.
	if hero != null and not hero.call("is_dead"):
		var ot: Variant = hero.get("order_attack_target")
		if ot != null and is_instance_valid(ot) and not ot.call("is_dead"):
			var tp: Vector2 = ot.get("position")
			draw_arc(tp, 28.0, 0, TAU, 32, Color(1.0, 0.36, 0.30, 0.85), 2.2, true)
			draw_line(tp + Vector2(-36, 0), tp + Vector2(-20, 0), Color(1.0, 0.36, 0.30), 2.0, true)
			draw_line(tp + Vector2(20, 0), tp + Vector2(36, 0), Color(1.0, 0.36, 0.30), 2.0, true)

	# Floating damage text.
	var f := _font_obj()
	for ft in world.get("floating_texts"):
		if bool(world.get("_show_damage_numbers")) == false and str(ft.get("kind", "damage")) == "damage":
			continue
		var ratio := clampf(float(ft["ttl"]) / maxf(0.01, float(ft["max_ttl"])), 0.0, 1.0)
		draw_string(f, ft["pos"] + Vector2(-60, 0), str(ft["text"]), HORIZONTAL_ALIGNMENT_CENTER, 120, int(ft.get("size", 14)), Color(ft["color"], ratio))
