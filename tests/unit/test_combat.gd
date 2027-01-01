extends GutTest

const BODY_SCRIPT := "res://scripts/core/body_component.gd"
const COMBAT_SCRIPT := "res://scripts/core/combat_resolver.gd"
const DATA_SCRIPT := "res://scripts/core/game_data.gd"

func _body(tier: String = "flesh") -> Variant:
	var b = load(BODY_SCRIPT).new()
	var ids := {}
	for s in ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg", "core"]:
		ids[s] = "part_%s_%s" % [tier, s]
	b.call("setup", ids)
	autofree(b)
	return b

func _der(acc_bonus: float = 0.0, eva: float = 5.0, arm_count: int = 2) -> Dictionary:
	return {
		"accuracy_add": acc_bonus,
		"evasion": eva,
		"arm_count": arm_count,
		"can_attack": arm_count > 0,
		"melee_damage_mult": 1.0,
		"ranged_damage_mult": 1.0,
		"crit_chance": 0.0,
		"strength": 5,
		"perception": 5,
	}

func _rng(seed_value: int = 99) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	return r

func test_core_protected_by_torso() -> void:
	if not ResourceLoader.exists(COMBAT_SCRIPT):
		assert_true(false, "RED: CombatResolver missing")
		return
	var c = load(COMBAT_SCRIPT)
	var b = _body()
	var r := _rng(1)
	for i in range(400):
		var slot: String = c.call("weighted_slot", b, "auto", {}, r)
		assert_ne(slot, "core", "core never selected by normal weighting while torso alive")
	var forced: Dictionary = c.call("resolve_bodies", _body(), _der(), "bandit", 1.0, b, _der(), load(DATA_SCRIPT).weapon_def("pistol"), "core", r)
	# Manual core while torso alive must not deal core damage.
	assert_gt(float(b.get_part("core")["hp"]), 0.0)
	assert_false(forced.get("hit_core", false))

func test_core_exposed_when_torso_destroyed() -> void:
	var c = load(COMBAT_SCRIPT)
	var b = _body()
	var r := _rng(5)
	b.call("receive_hit", "torso", 500.0, 100.0, "kinetic", r)
	assert_true(bool(b.call("is_downed")))
	var saw_core := false
	for i in range(80):
		var s: String = c.call("weighted_slot", b, "auto", {}, r)
		if s == "core":
			saw_core = true
			break
	assert_true(saw_core, "core weight positive once torso broken")
	# Aim directly at core: damage only core when hit lands.
	var p = load(DATA_SCRIPT).weapon_def("pistol")
	var res: Dictionary = {}
	for i in range(20):
		res = c.call("resolve_bodies", _body(), _der(80), "squad", 1.0, b, _der(0, 0), p, "core", r)
		if bool(res["hit"]):
			assert_eq(String(res["slot"]), "core")
			break
	assert_true(bool(res["hit"]))

func test_preferred_slot_hit_penalty_and_landing() -> void:
	var c = load(COMBAT_SCRIPT)
	var p = load(DATA_SCRIPT).weapon_def("rifle")
	var auto_c: float = c.call("chance_to_hit", _der(), _der(), p, 100.0, "auto", false)
	var pref_c: float = c.call("chance_to_hit", _der(), _der(), p, 100.0, "left_leg", false)
	assert_almost_eq(auto_c - pref_c, 18.0, 0.01)
	var target = _body()
	var res: Dictionary = {}
	for i in range(30):
		res = c.call("resolve_bodies", _body(), _der(50), "squad", 1.0, target, _der(0, 0), p, "right_arm", _rng(i + 100))
		if bool(res["hit"]):
			assert_eq(String(res["slot"]), "right_arm")
			break
	assert_true(bool(res["hit"]))

func test_armor_ratio_penetration_minimum_one() -> void:
	var c = load(COMBAT_SCRIPT)
	var b = _body("industrial")
	var knife = load(DATA_SCRIPT).weapon_def("machete").duplicate(true)
	knife["damage"] = 1.0
	knife["penetration"] = 0.0
	knife["accuracy"] = 100.0
	var res: Dictionary = {}
	for i in range(20):
		res = c.call("resolve_bodies", _body(), _der(50), "squad", 1.0, b, _der(), knife, "torso", _rng(i + 5))
		if bool(res["hit"]):
			assert_gte(int(res["damage"]), 1)
			break
	# Penetration should yield meaningfully higher damage against armor.
	var pen_w = knife.duplicate(true)
	pen_w["damage"] = 40.0
	var no_pen = _body("industrial")
	var hi_pen = _body("industrial")
	pen_w["penetration"] = 0.0
	var r1: Dictionary = c.call("resolve_bodies", _body(), _der(80), "squad", 1.0, no_pen, _der(), pen_w, "torso", _rng(2))
	pen_w["penetration"] = 40.0
	var r2: Dictionary = c.call("resolve_bodies", _body(), _der(80), "squad", 1.0, hi_pen, _der(), pen_w, "torso", _rng(2))
	if bool(r1["hit"]) and bool(r2["hit"]):
		assert_gt(int(r2["damage"]), int(r1["damage"]))

func test_shock_vs_metal_and_short_circuit() -> void:
	var c = load(COMBAT_SCRIPT)
	var arc = load(DATA_SCRIPT).weapon_def("arc_gun").duplicate(true)
	arc["accuracy"] = 100.0
	arc["damage"] = 30.0
	var metal_a = _body("scrap")
	var metal_b = _body("scrap")
	var r1: Dictionary = c.call("resolve_bodies", _body(), _der(30), "squad", 1.0, metal_a, _der(), arc, "left_arm", _rng(8))
	var flesh_b = _body()
	var r2: Dictionary = c.call("resolve_bodies", _body(), _der(30), "squad", 1.0, flesh_b, _der(), arc, "left_arm", _rng(8))
	assert_gt(int(r1.get("damage", 0)), int(r2.get("damage", 0)))
	# Armor on metal reduced in fair comparison? Test pure material multiplier via same torso armor override.
	var m_only = _body("scrap")
	m_only.get_part("left_arm")["armor_add"] = -6.0 # match flesh armor 0? flesh armor 2, set +2 instead below
	flesh_b.get_part("left_arm")["armor_add"] = 4.0 # armor 6 to match metal armor 6
	var a_m: Dictionary = c.call("resolve_bodies", _body(), _der(30), "squad", 1.0, m_only, _der(), arc, "left_arm", _rng(9))
	# Direct body comparison with fixed rng seeds isolates multiplier & crit=0.
	var flesh_c = _body()
	var metal_c = _body("scrap")
	metal_c.get_part("left_arm")["armor_add"] = 0.0
	flesh_c.get_part("left_arm")["armor_add"] = 4.0 # flesh 2+4=6, metal 6+0=6
	var rm: Dictionary = metal_c.call("receive_hit", "left_arm", 30.0, 9.0, "shock", _rng(11))
	var rf: Dictionary = flesh_c.call("receive_hit", "left_arm", 30.0, 9.0, "shock", _rng(11))
	# Body receives raw already multiplied by resolver; test CombatResolver raw damage field:
	assert_gt(int(r1["damage"]), 0)

func test_two_hand_single_arm_penalty() -> void:
	var c = load(COMBAT_SCRIPT)
	var p = load(DATA_SCRIPT).weapon_def("rifle")
	var two = _der()
	var one = _der(0, 5, 1)
	var ch2: float = c.call("chance_to_hit", two, _der(), p, 50.0, "auto", false)
	var ch1: float = c.call("chance_to_hit", one, _der(), p, 50.0, "auto", false)
	assert_gt(ch2 - ch1, 15.0)

func test_combat_deterministic_seed() -> void:
	var c = load(COMBAT_SCRIPT)
	var p = load(DATA_SCRIPT).weapon_def("rifle")
	var summary_a := []
	var summary_b := []
	for run in range(2):
		var target = _body()
		var out := []
		var r := _rng(424242)
		for i in range(30):
			var res: Dictionary = c.call("resolve_bodies", _body(), _der(), "squad", 1.0, target, _der(), p, "auto", r)
			out.append([bool(res["hit"]), String(res.get("slot", "")), int(res.get("damage", 0))])
		if run == 0:
			summary_a = out
		else:
			summary_b = out
	assert_eq(summary_a, summary_b, "same seed produces identical sequence")
