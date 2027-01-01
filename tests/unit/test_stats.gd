extends GutTest

const STATS_SCRIPT := "res://scripts/core/stats_component.gd"
const BODY_SCRIPT := "res://scripts/core/body_component.gd"

func _body() -> Variant:
	var b = load(BODY_SCRIPT).new()
	b.call("setup", {"head":"part_flesh_head","torso":"part_flesh_torso","left_arm":"part_flesh_left_arm","right_arm":"part_flesh_right_arm","left_leg":"part_flesh_left_leg","right_leg":"part_flesh_right_leg","core":"part_flesh_core"})
	autofree(b)
	return b

func _stats() -> Variant:
	if not ResourceLoader.exists(STATS_SCRIPT):
		return null
	var s = load(STATS_SCRIPT).new()
	autofree(s)
	return s

func test_derived_stats_return_to_base_after_equip_unequip() -> void:
	var s = _stats()
	if s == null:
		assert_true(false, "RED: StatsComponent missing")
		return
	var b = _body()
	var w = load("res://scripts/core/game_data.gd").weapon_def("pistol")
	var base_d: Dictionary = s.call("derive", b, w, 5.0, true)
	b.install_part("left_leg", {"id": "part_agile_left_leg", "hp": 95.0, "max_hp": 95.0})
	var boosted: Dictionary = s.call("derive", b, w, 5.0, true)
	assert_gt(float(boosted["move_speed"]), float(base_d["move_speed"]))
	assert_gt(float(boosted["evasion"]), float(base_d["evasion"]))
	b.install_part("left_leg", {"id": "part_flesh_left_leg", "hp": 64.0, "max_hp": 64.0})
	var restored: Dictionary = s.call("derive", b, w, 5.0, true)
	assert_almost_eq(float(restored["move_speed"]), float(base_d["move_speed"]), 0.001)
	assert_almost_eq(float(restored["evasion"]), float(base_d["evasion"]), 0.001)

func test_xp_curve_and_level_cap() -> void:
	var s = _stats()
	if s == null:
		assert_true(false, "RED")
		return
	assert_eq(int(s.call("xp_to_next", 1)), 60)
	assert_gt(int(s.call("xp_to_next", 5)), int(s.call("xp_to_next", 2)))
	var gained: int = s.call("gain_xp", 100000)
	assert_eq(int(s.get("level")), 12)
	assert_eq(int(s.get("attribute_points")), 22)
	assert_eq(gained, 11)

func test_allocate_point_limits() -> void:
	var s = _stats()
	if s == null:
		assert_true(false, "RED")
		return
	assert_false(bool(s.call("allocate_point", "strength")))
	s.call("gain_xp", 60)
	assert_true(bool(s.call("allocate_point", "strength")))
	assert_eq(int(s.get("attrs")["strength"]), 6)
	assert_false(bool(s.call("allocate_point", "luck")))

func test_carry_overweight_and_well_fed() -> void:
	var s = _stats()
	if s == null:
		assert_true(false, "RED")
		return
	var b = _body()
	var d_light: Dictionary = s.call("derive", b, {}, 10.0, true)
	var cap := float(d_light["carry_capacity"])
	var d_heavy: Dictionary = s.call("derive", b, {}, cap * 2.0, true)
	assert_lt(float(d_heavy["move_speed"]), float(d_light["move_speed"]))
	s.set("well_fed_timer", 50.0)
	var d_fed: Dictionary = s.call("derive", b, {}, 10.0, true)
	assert_gt(float(d_fed["move_speed"]), float(d_light["move_speed"]))
	assert_gt(float(d_fed["accuracy_add"]), float(d_light["accuracy_add"]))
