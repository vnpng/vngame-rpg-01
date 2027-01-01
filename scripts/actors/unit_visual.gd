class_name UnitVisual
extends Node2D

const FONT_PATH := "res://assets/fonts/NotoSansCJK-Regular.ttc"
static var _cached_font: Font = null

var unit: Node2D = null
var world_ref: Node = null

func _ready() -> void:
	z_index = 2
	if _cached_font == null and ResourceLoader.exists(FONT_PATH):
		_cached_font = ResourceLoader.load(FONT_PATH) as Font

func _process(_delta: float) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	queue_redraw()

func _font() -> Font:
	if _cached_font != null:
		return _cached_font
	return ThemeDB.fallback_font

func _slot_color(slot: String) -> Color:
	var info: Dictionary = unit.body.slot_info(slot)
	if bool(info.get("empty", true)):
		return Color(0.18, 0.20, 0.23)
	var c: Array = info.get("color", [0.6, 0.6, 0.6])
	var col := Color(float(c[0]), float(c[1]), float(c[2]))
	var hp_ratio := float(info.get("ratio", 1.0))
	if bool(info.get("destroyed", false)):
		return Color(0.22, 0.21, 0.23)
	if hp_ratio < 0.45:
		col = col.lerp(Color(0.62, 0.22, 0.20), (0.45 - hp_ratio) * 1.4)
	return col

func _draw() -> void:
	if unit == null or not is_instance_valid(unit) or not unit.has_method("is_dead"):
		return
	var s := float(unit.get("scale_factor"))
	var is_boss := str(unit.get("archetype_id")) == "boss"
	var dead: bool = unit.call("is_dead")
	var downed: bool = unit.call("is_downed")
	var aim := float(unit.get("aim_angle"))
	var dir_sign := -1.0 if cos(aim) < -0.05 else 1.0
	var walk_phase := float(unit.get("walk_phase"))
	var accent: Color = unit.get("accent_color")
	var sel_id := ""
	if world_ref != null and is_instance_valid(world_ref):
		sel_id = str(world_ref.get("selected_unit_id"))

	# Shadow and selection/faction rings.
	draw_set_transform(Vector2(0, 17 * s), 0.0, Vector2(1.0, 0.42))
	draw_circle(Vector2.ZERO, 22.0 * s, Color(0, 0, 0, 0.34))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

	var team := str(unit.get("team"))
	var ring_col := accent
	if team == "bandit" or team == "hospital":
		ring_col = Color(0.92, 0.30, 0.26, 0.75)
	elif team == "squad":
		ring_col = Color(0.28, 0.86, 0.80, 0.85)
	elif team == "civilian":
		ring_col = Color(0.95, 0.80, 0.36, 0.8)
	draw_arc(Vector2(0, 18 * s), 21.0 * s, 0.0, TAU, 32, Color(ring_col, 0.48 if dead else 0.78), 2.0, true)

	if persistent_is_selected(sel_id):
		_draw_selection_brackets(28.0 * s, Color(1.0, 0.86, 0.36, 0.95))

	if dead:
		_draw_corpse(s)
		return

	if downed:
		# Draw toppled silhouette horizontally; missing limbs stay absent.
		draw_set_transform(Vector2(0, 12 * s), 1.15, Vector2(s, s))
		_draw_body_upright(aim, s, accent, is_boss, true)
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	else:
		draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
		_draw_body_upright(aim, s, accent, is_boss, false)

	# Stealth outline & low-health hit flash overlay.
	if bool(unit.get("stealth")):
		draw_arc(Vector2(0, -4 * s), 25 * s, 0.0, TAU, 28, Color(0.35, 0.9, 0.95, 0.55), 1.6, true)
	if float(unit.get("hit_flash")) > 0.0:
		draw_circle(Vector2(0, -4 * s), 23 * s, Color(1.0, 0.45, 0.38, clampf(float(unit.get("hit_flash")) * 2.4, 0.0, 0.55)))

	_draw_nameplate(s, downed)

func persistent_is_selected(sel_id: String) -> bool:
	return str(unit.get("persistent_id")) == sel_id

func _draw_selection_brackets(r: float, col: Color) -> void:
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var corner := Vector2(sx * r, sy * r * 0.95)
			draw_line(corner, corner + Vector2(-sx * 9, 0), col, 2.2, true)
			draw_line(corner, corner + Vector2(0, -sy * 9), col, 2.2, true)

func _draw_corpse(s: float) -> void:
	draw_set_transform(Vector2(0, 10), 0.35, Vector2(s, s))
	var dark := Color(0.28, 0.25, 0.27)
	draw_circle(Vector2(0, -16), 9.5, dark.darkened(0.15))
	draw_colored_polygon(PackedVector2Array([Vector2(-13, -7), Vector2(13, -7), Vector2(11, 13), Vector2(-11, 13)]), dark)
	if not unit.body.is_empty("left_arm"):
		draw_line(Vector2(-11, -3), Vector2(-25, 7), dark, 7.0, true)
	if not unit.body.is_empty("right_arm"):
		draw_line(Vector2(11, -3), Vector2(25, 7), dark, 7.0, true)
	if not unit.body.is_empty("left_leg"):
		draw_line(Vector2(-6, 12), Vector2(-9, 30), dark, 7.5, true)
	if not unit.body.is_empty("right_leg"):
		draw_line(Vector2(6, 12), Vector2(9, 30), dark, 7.5, true)
	draw_line(Vector2(-6, -22), Vector2(6, -10), Color(0.92, 0.28, 0.30), 2.4, true)
	draw_line(Vector2(6, -22), Vector2(-6, -10), Color(0.92, 0.28, 0.30), 2.4, true)
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

func _draw_body_upright(aim: float, s: float, accent: Color, is_boss: bool, downed: bool) -> void:
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)
	# Legs drawn behind torso.
	var wp := float(unit.get("walk_phase"))
	var walk := sin(wp) * 3.5 if not downed else 0.0
	_draw_leg("left_leg", Vector2(-12, 12), Vector2(-14 - walk * 1.2, 32), s)
	_draw_leg("right_leg", Vector2(12, 12), Vector2(14 + walk * 1.2, 32), s)

	var torso_col := _slot_color("torso")
	var torso_tw := 15.0 if str(unit.body.slot_info("torso").get("series", "")) == "industrial" else 12.5
	if is_boss:
		torso_tw += 4.0
	# Back glow halo for proto parts / boss.
	if str(unit.body.slot_info("torso").get("series", "")) == "proto" or is_boss:
		draw_circle(Vector2(0, 0), 22.0, Color(0.25, 0.95, 0.90, 0.12))

	if not unit.body.is_empty("torso"):
		var torso_pts := PackedVector2Array([
			Vector2(-torso_tw, -10), Vector2(torso_tw, -10), Vector2(torso_tw + 1.5, 5), Vector2(torso_tw - 3, 15),
			Vector2(-torso_tw + 3, 15), Vector2(-torso_tw - 1.5, 5),
		])
		draw_colored_polygon(torso_pts, torso_col)
		draw_polyline(torso_pts + PackedVector2Array([torso_pts[0]]), torso_col.darkened(0.5), 2.0, true)
		# Collar and chest plate stripe.
		draw_line(Vector2(-torso_tw + 2, -6), Vector2(torso_tw - 2, -6), accent, 2.2, true)
		var tr := float(unit.body.slot_info("torso")["ratio"])
		if tr < 0.55:
			draw_line(Vector2(-4, -3), Vector2(3, 5), Color(0.12, 0.12, 0.14), 2.0, true)
			draw_line(Vector2(3, 5), Vector2(-2, 11), Color(0.12, 0.12, 0.14), 1.8, true)
		# Rivets.
		for rx in [-torso_tw + 4, torso_tw - 4]:
			draw_circle(Vector2(rx, -7), 1.4, Color(0.85, 0.78, 0.62, 0.75))

	# Core hex on chest: bright until core critically low.
	if not unit.body.is_empty("core"):
		var core_info: Dictionary = unit.body.slot_info("core")
		var cr := float(core_info["ratio"])
		var core_col := Color(0.31, 0.95, 0.88).lerp(Color(0.95, 0.22, 0.30), 1.0 - cr)
		if float(unit.get("reload_timer")) > 0.0:
			core_col = core_col.lerp(Color(1.0, 0.78, 0.25), 0.35)
		var hex := PackedVector2Array()
		for i in range(6):
			var a := TAU * float(i) / 6.0
			hex.append(Vector2(cos(a) * 5.5, sin(a) * 6.0 - 1.0))
				if cr > 0.5:
			var glow_col := Color(core_col.r, core_col.g, core_col.b, 0.25)
			draw_circle(Vector2(0, -1), 10.0, glow_col)
		draw_colored_polygon(hex, core_col)
		draw_polyline(hex + PackedVector2Array([hex[0]]), Color(0.08, 0.14, 0.16), 1.5, true)

	# Arms and held weapon; missing arm stays absent.
	var muzzle_dir := Vector2(cos(aim), sin(aim))
	var left_sh := Vector2(-torso_tw - 3.0, -6)
	var right_sh := Vector2(torso_tw + 3.0, -6)
	var weapon: Dictionary = unit.combat_weapon() if unit.has_method("combat_weapon") else {}
	var is_two := int(weapon.get("hands", 1)) == 2
	var right_hand := muzzle_dir * 18.0 + Vector2(3 * (1 if cos(aim) >= 0 else -1), 2)
	var left_hand := muzzle_dir * (15.0 if is_two else 13.0) + Vector2(-4 * (1 if cos(aim) >= 0 else -1), 3)
	_draw_arm("left_arm", left_sh, left_hand, s)
	_draw_weapon(muzzle_dir, right_hand, s, str(weapon.get("id", "wrench")))
	_draw_arm("right_arm", right_sh, right_hand, s)
	if is_two and not unit.body.is_destroyed("left_arm"):
		draw_circle(left_hand, 3.5, _slot_color("left_arm"))

	# Head helmet/face at top.
	if not unit.body.is_empty("head"):
		var hc := _slot_color("head")
		var head_pos := Vector2(0, -21)
		draw_circle(head_pos, 10.5, hc)
		draw_arc(head_pos, 10.5, 0.0, TAU, 24, hc.darkened(0.55), 2.0, true)
		var visor_off := muzzle_dir * 3.2 + Vector2(0, -0.5)
		draw_line(head_pos + visor_off + Vector2(-4.5, 0), head_pos + visor_off + Vector2(4.5, 0), accent.lightened(0.25), 3.0, true)
		# Helmet antenna for high tier.
		if int(unit.body.slot_info("head").get("tier", 1)) >= 3:
			draw_line(head_pos + Vector2(7, -6), head_pos + Vector2(10, -15), accent, 1.8, true)
			draw_circle(head_pos + Vector2(10, -15), 1.8, accent)
	if is_boss:
		# Signature horns/antennas on the overseer chassis.
		draw_line(Vector2(-11, -25), Vector2(-21, -39), Color(0.95, 0.45, 0.78), 3.0, true)
		draw_line(Vector2(11, -25), Vector2(21, -39), Color(0.95, 0.45, 0.78), 3.0, true)

func _draw_leg(slot: String, hip: Vector2, foot: Vector2, s: float) -> void:
	if unit.body.is_empty(slot):
		# Tiny hip socket marker shows an absent limb rather than invisible damage.
		draw_circle(hip, 3.2, Color(0.20, 0.21, 0.23))
		return
	var col := _slot_color(slot)
	if unit.body.is_destroyed(slot):
		draw_line(hip, hip.lerp(foot, 0.45), col, 8.0, true)
		draw_circle(hip.lerp(foot, 0.45), 4.2, Color(0.10, 0.10, 0.11))
		return
	draw_line(hip, foot, col, 8.5, true)
	draw_line(hip, foot, col.darkened(0.28), 2.0, true)
	draw_circle(foot, 4.8, Color(0.16, 0.18, 0.21))

func _draw_arm(slot: String, shoulder: Vector2, hand: Vector2, s: float) -> void:
	if unit.body.is_empty(slot):
		draw_circle(shoulder, 3.6, Color(0.19, 0.20, 0.22))
		return
	var col := _slot_color(slot)
	var elbow := shoulder.lerp(hand, 0.55) + Vector2(0, 4.5)
	if unit.body.is_destroyed(slot):
		draw_line(shoulder, shoulder.lerp(hand, 0.42), col, 8.0, true)
		draw_circle(shoulder.lerp(hand, 0.42), 4.0, Color(0.10, 0.10, 0.11))
		return
	draw_line(shoulder, elbow, col, 7.8, true)
	draw_line(elbow, hand, col.darkened(0.08), 7.0, true)
	draw_circle(hand, 3.6, col.darkened(0.25))

func _draw_weapon(dir: Vector2, hand: Vector2, s: float, wid: String) -> void:
	if wid == "fists" or unit.body.modifiers()["arm_count"] == 0:
		return
	var angle := dir.angle()
	draw_set_transform(hand, angle, Vector2.ONE)
	var dark_metal := Color(0.16, 0.19, 0.23)
	var bright_metal := Color(0.62, 0.68, 0.72)
	match wid:
		"wrench":
			draw_rect(Rect2(-4, -2.5, 24, 5), Color(0.48, 0.52, 0.56))
			draw_rect(Rect2(16, -7, 7, 14), Color(0.55, 0.58, 0.62))
			draw_rect(Rect2(19, -3, 5, 6), Color(0.12, 0.13, 0.15))
		"machete", "surgical_saw", "proto_blade":
			var blade_col := Color(0.78, 0.82, 0.85) if wid != "proto_blade" else Color(0.55, 0.95, 0.96)
			draw_colored_polygon(PackedVector2Array([Vector2(0, -3), Vector2(28, -5), Vector2(34, 0), Vector2(0, 3)]), blade_col)
			draw_rect(Rect2(-6, -3, 7, 6), Color(0.35, 0.22, 0.14))
		"heavy_hammer":
			draw_rect(Rect2(-6, -2.5, 32, 5), Color(0.32, 0.25, 0.19))
			draw_rect(Rect2(18, -11, 14, 22), Color(0.38, 0.44, 0.50))
			draw_rect(Rect2(18, -11, 14, 4), Color(0.95, 0.65, 0.22))
		"pistol":
			draw_rect(Rect2(-4, -3.5, 18, 7), dark_metal)
			draw_rect(Rect2(0, 2, 5, 7), dark_metal.lightened(0.15))
			draw_rect(Rect2(-3, -4.5, 16, 2), bright_metal)
		"smg":
			draw_rect(Rect2(-8, -4, 28, 8), dark_metal)
			draw_rect(Rect2(4, 3, 5, 12), Color(0.24, 0.28, 0.32))
			draw_rect(Rect2(16, -2, 10, 4), bright_metal.darkened(0.2))
		"shotgun":
			draw_rect(Rect2(-12, -5, 20, 9), Color(0.36, 0.23, 0.16))
			draw_rect(Rect2(2, -5, 34, 7), dark_metal)
			draw_rect(Rect2(4, 2, 26, 4), bright_metal.darkened(0.3))
		"rifle", "proto_rifle", "boss_cannon":
			var col := Color(0.14, 0.19, 0.24) if wid != "proto_rifle" else Color(0.78, 0.82, 0.86)
			draw_rect(Rect2(-14, -5, 24, 10), col)
			draw_rect(Rect2(8, -3.5, 38, 7), col.darkened(0.12))
			draw_rect(Rect2(-3, -10, 16, 5), Color(0.22, 0.30, 0.35))
			draw_rect(Rect2(22, -7, 18, 2), Color(0.32, 0.92, 0.88) if wid == "proto_rifle" else Color(0.95, 0.62, 0.25))
		"arc_gun":
			draw_rect(Rect2(-9, -5, 32, 10), dark_metal)
			for cx in [6, 14, 22]:
				draw_rect(Rect2(cx, -7, 3, 14), Color(0.35, 0.90, 0.98))
		_:
			draw_rect(Rect2(-4, -3, 22, 6), dark_metal)
	if float(unit.get("muzzle_flash")) > 0.0 and wid not in ["wrench", "machete", "heavy_hammer", "surgical_saw", "proto_blade"]:
		var mx := 48.0 if wid in ["rifle", "proto_rifle", "boss_cannon"] else (36.0 if wid == "shotgun" else 30.0)
		draw_colored_polygon(PackedVector2Array([Vector2(mx - 4, 0), Vector2(mx + 13, -6), Vector2(mx + 8, 0), Vector2(mx + 13, 6)]), Color(1.0, 0.86, 0.36, 0.95))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)

func _draw_nameplate(s: float, downed: bool) -> void:
	var f := _font()
	var name_text := str(unit.get("display_name"))
	var team := str(unit.get("team"))
	var name_col := Color(0.90, 0.95, 0.96)
	if team in ["bandit", "hospital"]:
		name_col = Color(1.0, 0.72, 0.66)
	elif team == "civilian":
		name_col = Color(1.0, 0.88, 0.58)
	var y0 := -50.0 * s
	# Nameplate shadow background for readability.
		draw_rect(Rect2(-62, y0 - 12, 124, 16), Color(0.05, 0.08, 0.12, 0.75))
		draw_string(f, Vector2(-55, y0), name_text, HORIZONTAL_ALIGNMENT_CENTER, 110, 12, name_col)

	# Seven tiny HP bars, each is one body part.
	var slots := ["head", "left_arm", "left_leg", "torso", "core", "right_leg", "right_arm"]
	var start_x := -30.0
	var bar_w := 9.0
	var bar_gap := 11.0  # bar width + gap
		var info: Dictionary = unit.body.slot_info(str(slots[i]))
		var ratio := float(info.get("ratio", 0.0))
		var bx := start_x + float(i) * bar_gap
		draw_rect(Rect2(bx, y0 + 4, bar_w, 5), Color(0.08, 0.09, 0.11, 0.85))
		var hc := Color(0.36, 0.86, 0.54)
		if ratio <= 0.0:
			hc = Color(0.25, 0.22, 0.24)
		elif ratio < 0.3:
			hc = Color(0.93, 0.30, 0.30)
		elif ratio < 0.6:
			hc = Color(0.96, 0.72, 0.25)
		draw_rect(Rect2(bx, y0 + 4, bar_w * ratio, 5), hc)

	var status := ""
	if downed:
		status = "倒地 · 芯核休克"
	var mods: Dictionary = unit.body.modifiers()
	if not downed:
		if int(mods["leg_count"]) == 0:
			status = "爬行"
		elif int(mods["arm_count"]) == 0:
			status = "双臂失效"
		elif float(mods["bleed_total"]) >= 1.5:
			status = "出血"
		elif bool(unit.get("stealth")):
			status = "潜行"
	if status != "":
		draw_string(f, Vector2(-60, y0 - 3), status, HORIZONTAL_ALIGNMENT_CENTER, 120, 11, Color(1.0, 0.55, 0.45))
