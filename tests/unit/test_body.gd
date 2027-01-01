extends GutTest

const BODY_SCRIPT := "res://scripts/core/body_component.gd"

func _make_body(has_cap: bool = true) -> Variant:
	if not ResourceLoader.exists(BODY_SCRIPT):
		return null
	var script = load(BODY_SCRIPT)
	var body = script.new()
	var ids := {}
	for slot in ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg", "core"]:
		ids[slot] = "part_flesh_" + slot
	# Scrap legs/core for non-bleed checks can be installed per test.
	body.call("setup", ids, {})
	body.set("has_capacitor", has_cap)
	autofree(body)
	return body

func _slot_hp(body: Variant, slot: String) -> float:
	var p: Dictionary = body.call("get_part", slot)
	return float(p.get("hp", -999.0))

func test_seven_independent_parts_and_hp_not_shared() -> void:
	var body = _make_body()
	if body == null:
		assert_true(false, "RED: BodyComponent script missing")
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var before: Dictionary = {}
	for s in ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg", "core"]:
		before[s] = _slot_hp(body, s)
	var res: Dictionary = body.call("receive_hit", "left_arm", 20.0, 10.0, "kinetic", rng)
	assert_gt(float(res["damage"]), 0.0)
	assert_almost_eq(_slot_hp(body, "left_arm"), float(before["left_arm"]) - float(res["damage"]), 0.01)
	for s in before:
		if s != "left_arm":
			assert_almost_eq(_slot_hp(body, s), float(before[s]), 0.01, "other slot must not lose hp: " + s)

func test_material_bleed_and_acid_rules() -> void:
	var body = _make_body()
	if body == null:
		assert_true(false, "RED: BodyComponent missing")
		return
	# Install metal arm and verify acid immunity / low bleed via direct helpers.
	var entry := {"id": "part_scrap_left_arm", "hp": 78.0, "max_hp": 78.0}
	body.call("install_part", "left_arm", entry)
	var acid_metal: float = body.call("apply_environment", "left_arm", 10.0)
	assert_eq(acid_metal, 0.0, "metal limb immune to acid")
	var acid_flesh: float = body.call("apply_environment", "left_leg", 10.0)
	assert_almost_eq(acid_flesh, 10.0, 0.01, "flesh leg loses acid damage")
	var metal_bleed: float = body.call("apply_bleed", "left_arm", 4.0)
	assert_lt(metal_bleed, 0.5, "metal part resists ordinary bleed")

func test_arm_modifiers_and_two_handed_penalty() -> void:
	var body = _make_body()
	if body == null:
		assert_true(false, "RED")
		return
	# Destroy left arm via non-severing damage (exact hp).
	var hp_left := _slot_hp(body, "left_arm")
	body.call("receive_hit", "left_arm", hp_left + 1.0, 100.0, "kinetic", _rng())
	var m1: Dictionary = body.call("modifiers")
	assert_eq(int(m1["arm_count"]), 1)
	var entry := {"id": "part_scrap_right_arm", "hp": 78.0, "max_hp": 78.0}
	body.call("install_part", "right_arm", entry)
	body.call("receive_hit", "right_arm", 999.0, 100.0, "kinetic", _rng())
	var m0: Dictionary = body.call("modifiers")
	assert_eq(int(m0["arm_count"]), 0)
	assert_false(bool(m0["can_attack"]))

func test_leg_destroy_and_crawl_rules() -> void:
	var body = _make_body()
	if body == null:
		assert_true(false, "RED")
		return
	var base_move: float = body.call("modifiers")["base_move_mult"]
	assert_almost_eq(base_move, 1.0, 0.02)
	body.call("receive_hit", "left_leg", 999.0, 100.0, "kinetic", _rng())
	var one_leg: float = body.call("modifiers")["base_move_mult"]
	assert_almost_eq(one_leg, 0.55, 0.02)
	body.call("receive_hit", "right_leg", 999.0, 100.0, "kinetic", _rng())
	var crawl: float = body.call("modifiers")["base_move_mult"]
	assert_almost_eq(crawl, 0.24, 0.02)

func test_head_destroy_not_fatal_but_penalized() -> void:
	var body = _make_body()
	if body == null:
		assert_true(false, "RED")
		return
	body.call("receive_hit", "head", 999.0, 100.0, "kinetic", _rng())
	assert_false(bool(body.call("is_dead")))
	assert_false(bool(body.call("is_downed")))
	var m: Dictionary = body.call("modifiers")
	assert_lte(float(m["accuracy_add"]), -25.0)
	assert_lt(float(m["sight_mult"]), 0.6)

func test_torso_zero_downed_and_core_shock() -> void:
	var body = _make_body(false)
	if body == null:
		assert_true(false, "RED")
		return
	body.call("receive_hit", "torso", 999.0, 100.0, "kinetic", _rng())
	assert_true(bool(body.call("is_downed")))
	assert_false(bool(body.call("is_dead")))
	var core_before := _slot_hp(body, "core")
	body.call("tick", 2.0)
	assert_almost_eq(_slot_hp(body, "core"), core_before - 4.4, 0.05, "2.2 core shock per sec")

func test_emergency_capacitor_and_enemy_without_it() -> void:
	var hero = _make_body(true)
	var npc = _make_body(false)
	if hero == null or npc == null:
		assert_true(false, "RED")
		return
	hero.call("receive_hit", "torso", 999.0, 100.0, "kinetic", _rng())
	npc.call("receive_hit", "torso", 999.0, 100.0, "kinetic", _rng())
	for i in range(105):
		hero.call("tick", 0.1)
		npc.call("tick", 0.1)
	assert_false(bool(hero.call("is_downed")), "hero capacitor seals torso after 10s")
	assert_gt(_slot_hp(hero, "torso"), 0.0)
	assert_true(bool(npc.call("is_downed")), "normal enemy has no capacitor auto-seal")

func test_only_core_zero_causes_death() -> void:
	var body = _make_body(false)
	if body == null:
		assert_true(false, "RED")
		return
	for slot in ["head", "left_arm", "right_arm", "left_leg", "right_leg"]:
		body.call("receive_hit", slot, 500.0, 100.0, "slash", _rng())
	assert_false(bool(body.call("is_dead")), "losing five non-core parts never kills directly")
	body.call("receive_hit", "torso", 500.0, 100.0, "kinetic", _rng())
	assert_false(bool(body.call("is_dead")), "torso zero downs, still not dead")
	body.call("receive_hit", "core", 500.0, 100.0, "kinetic", _rng())
	assert_true(bool(body.call("is_dead")), "core zero is death")

func test_sever_drop_and_repair_backpack_part() -> void:
	var body = _make_body()
	if body == null:
		assert_true(false, "RED")
		return
	# Force a small-hp arm so moderate high overkill exceeds 28% max_hp and threshold >=46 or slash.
	var p: Dictionary = body.get_part("left_arm")
	p["hp"] = 10.0
	var res: Dictionary = body.call("receive_hit", "left_arm", 70.0, 20.0, "slash", _rng())
	assert_true(bool(res["detached"]), "slash overkill detaches limb")
	assert_true(bool(body.call("is_empty", "left_arm")))

func test_serialize_deserialize_preserves_exact_hp_and_detached_slots() -> void:
	var body = _make_body()
	if body == null:
		assert_true(false, "RED")
		return
	body.get_part("torso")["hp"] = 41.25
	body.get_part("torso")["bleed"] = 2.5
	body.call("detach_or_clear", "right_arm")
	var data: Dictionary = body.call("serialize")
	var clone = _make_body()
	clone.call("deserialize", data)
	assert_almost_eq(_slot_hp(clone, "torso"), 41.25, 0.001)
	assert_true(bool(clone.call("is_empty", "right_arm")))
	assert_almost_eq(float(clone.get_part("torso")["bleed"]), 2.5, 0.001)

func _rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = 12345
	return r
