extends GutTest

const MED_SCRIPT := "res://scripts/core/medical_service.gd"
const BODY_SCRIPT := "res://scripts/core/body_component.gd"
const INV_SCRIPT := "res://scripts/core/inventory_component.gd"

func _body(tier: String = "flesh") -> Variant:
	var b = load(BODY_SCRIPT).new()
	var ids := {}
	for s in ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg", "core"]:
		ids[s] = "part_%s_%s" % [tier, s]
	b.call("setup", ids)
	b.has_capacitor = true
	autofree(b)
	return b

func _inv() -> Variant:
	var i = load(INV_SCRIPT).new()
	autofree(i)
	return i

func _uid_of(inv: Variant, id: String) -> String:
	for e in inv.get("entries"):
		if String(e["id"]) == id:
			return String(e["uid"])
	return ""

func test_assemble_preserves_both_durabilities() -> void:
	if not ResourceLoader.exists(MED_SCRIPT):
		assert_true(false, "RED: MedicalService missing")
		return
	var m = load(MED_SCRIPT)
	var b = _body()
	b.get_part("left_arm")["hp"] = 44.0
	var inv = _inv()
	inv.call("add_item", "part_scrap_left_arm", 1, 61.0)
	var uid := _uid_of(inv, "part_scrap_left_arm")
	var wallet := {"scrap": 100}
	var res: Dictionary = m.call("assemble", b, inv, "left_arm", uid, wallet, true, 5, false)
	assert_true(bool(res["ok"]), str(res))
	assert_almost_eq(float(b.get_part("left_arm")["hp"]), 61.0, 0.01, "new part keeps backpack hp")
	var old_found := false
	for e in inv.get("entries"):
		if String(e["id"]) == "part_flesh_left_arm":
			old_found = true
			assert_almost_eq(float(e["hp"]), 44.0, 0.01, "old part returns at exact remaining hp")
	assert_true(old_found, "old intact part returned to backpack")

func test_install_low_durability_part_does_not_full_heal() -> void:
	var m = load(MED_SCRIPT)
	var b = _body()
	var inv = _inv()
	inv.call("add_item", "part_industrial_right_leg", 1, 12.0)
	var uid := _uid_of(inv, "part_industrial_right_leg")
	var wallet := {"scrap": 200}
	var res: Dictionary = m.call("assemble", b, inv, "right_leg", uid, wallet, true, 5, false)
	assert_true(bool(res["ok"]))
	assert_almost_eq(float(b.get_part("right_leg")["hp"]), 12.0, 0.01)

func test_destroyed_old_part_salvaged() -> void:
	var m = load(MED_SCRIPT)
	var b = _body()
	var inv = _inv()
	b.get_part("left_arm")["hp"] = 0.0
	inv.call("add_item", "part_agile_left_arm", 1, 88.0)
	var uid := _uid_of(inv, "part_agile_left_arm")
	var wallet := {"scrap": 100}
	var before_scrap := int(wallet["scrap"])
	var res: Dictionary = m.call("assemble", b, inv, "left_arm", uid, wallet, true, 5, false)
	assert_true(bool(res["ok"]))
	assert_eq(int(res.get("salvaged_scrap", 0)) > 0, true)
	for e in inv.get("entries"):
		assert_ne(String(e["id"]), "part_flesh_left_arm", "wrecked old part not added as installable item")
	assert_eq(int(wallet["scrap"]), before_scrap - int(res["fee"]) + int(res["salvaged_scrap"]))

func test_assemble_invalid_conditions_atomic() -> void:
	var m = load(MED_SCRIPT)
	var b = _body()
	var inv = _inv()
	inv.call("add_item", "part_scrap_left_arm", 1)
	inv.call("add_item", "part_scrap_left_leg", 1)
	var arm_uid := _uid_of(inv, "part_scrap_left_arm")
	var leg_uid := _uid_of(inv, "part_scrap_left_leg")
	var orig_arm := float(b.get_part("left_arm")["hp"])
	# Far from bench.
	var wallet := {"scrap": 100}
	var r1: Dictionary = m.call("assemble", b, inv, "left_arm", arm_uid, wallet, false, 5, false)
	assert_false(bool(r1["ok"]))
	# Wrong slot.
	var r2: Dictionary = m.call("assemble", b, inv, "left_arm", leg_uid, wallet, true, 5, false)
	assert_false(bool(r2["ok"]))
	# Insufficient money.
	wallet["scrap"] = 0
	b.set("has_capacitor", true)
	var poor_eng: int = 5
	var r3: Dictionary = m.call("assemble", b, inv, "left_arm", arm_uid, wallet, true, poor_eng, false)
	assert_false(bool(r3["ok"]))
	assert_almost_eq(float(b.get_part("left_arm")["hp"]), orig_arm, 0.01)
	assert_eq(int(inv.call("count_id", "part_scrap_left_arm")), 1)
	assert_eq(int(wallet["scrap"]), 0)

func test_core_swap_confirmation_and_death_rule() -> void:
	var m = load(MED_SCRIPT)
	var b = _body()
	var inv = _inv()
	inv.call("add_item", "part_scrap_core", 1)
	var uid := _uid_of(inv, "part_scrap_core")
	var wallet := {"scrap": 100}
	var r1: Dictionary = m.call("assemble", b, inv, "core", uid, wallet, true, 5, false)
	assert_true(bool(r1.get("need_confirm", false)), "core swap first call asks confirmation")
	assert_eq(float(b.get_part("core")["max_hp"]), 60.0)
	var r2: Dictionary = m.call("assemble", b, inv, "core", uid, wallet, true, 5, true)
	assert_true(bool(r2["ok"]))
	assert_eq(float(b.get_part("core")["max_hp"]), 88.0)
	# Kill core, then attempt swap cannot revive.
	b.call("receive_hit", "core", 9999.0, 999.0, "kinetic", _rng())
	assert_true(bool(b.call("is_dead")))
	inv.call("add_item", "part_proto_core", 1)
	var uid2 := _uid_of(inv, "part_proto_core")
	var r3: Dictionary = m.call("assemble", b, inv, "core", uid2, wallet, true, 5, true)
	assert_false(bool(r3["ok"]))
	assert_true(bool(b.call("is_dead")))

func test_bench_repair_destroyed_torso_recovers() -> void:
	var m = load(MED_SCRIPT)
	var b = _body()
	b.get_part("torso")["hp"] = 0.0
	assert_true(bool(b.call("is_downed")))
	var inv = _inv()
	var wallet := {"scrap": 200}
	var res: Dictionary = m.call("bench_repair", b, inv, wallet, "torso", 5, false)
	assert_true(bool(res["ok"]), str(res))
	assert_false(bool(b.call("is_downed")))
	assert_gt(float(b.get_part("torso")["hp"]), 0.0)

func test_field_treat_priority_and_resources() -> void:
	var m = load(MED_SCRIPT)
	var b = _body()
	var inv = _inv()
	# Downed takes priority over bleeding and damage.
	b.get_part("torso")["hp"] = 0.0
	b.apply_bleed("head", 3.0)
	inv.call("add_item", "med_gel", 2)
	var r1: Dictionary = m.call("field_treat", b, inv, 5)
	assert_true(bool(r1["ok"]))
	assert_false(bool(b.call("is_downed")), "downed torso restored first")
	assert_eq(int(inv.call("count_id", "med_gel")), 1, "one gel consumed for emergency seal")
	# Now bleed priority over ordinary part damage.
	b.get_part("left_arm")["hp"] = 20.0
	var r2: Dictionary = m.call("field_treat", b, inv, 5)
	assert_true(bool(r2["ok"]))
	assert_eq(int(inv.call("count_id", "med_gel")), 0)
	assert_lt(float(b.get_part("head")["bleed"]), 0.5)
	# No gel left -> does not consume gel or produce fake heal.
	b.get_part("left_leg")["hp"] = 20.0
	var leg_hp := float(b.get_part("left_leg")["hp"])
	var r3: Dictionary = m.call("field_treat", b, inv, 5)
	assert_false(bool(r3["ok"]))
	assert_almost_eq(float(b.get_part("left_leg")["hp"]), leg_hp, 0.01)

func _rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = 3
	return r
