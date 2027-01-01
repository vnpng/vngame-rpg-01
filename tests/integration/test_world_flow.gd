extends GutTest

const WORLD_SCRIPT := "res://scripts/world/game_world.gd"
const COMBAT_SCRIPT := "res://scripts/core/combat_resolver.gd"
const DATA_SCRIPT := "res://scripts/core/game_data.gd"

func _world(seed_value: int = 12345) -> Variant:
	if not ResourceLoader.exists(WORLD_SCRIPT):
		return null
	var w = load(WORLD_SCRIPT).new()
	w.auto_simulate = false
	add_child_autofree(w)
	w.call("build_new_game", "normal", seed_value, "阿铁")
	return w

func _landmark_pos(key: String) -> Vector2:
	load(DATA_SCRIPT).ensure_loaded()
	var arr: Array = load(DATA_SCRIPT).balance["landmarks"][key]
	return Vector2(float(arr[0]), float(arr[1]))

func test_map_landmarks_reachable() -> void:
	var w = _world(101)
	if w == null:
		assert_true(false, "RED: GameWorld missing")
		return
	for lm in ["base_terminal", "power_box", "captain_pos", "hospital_gate", "wastes_assembly", "clinic_crate", "lingqi_pos"]:
		var p := _landmark_pos(lm)
		assert_true(bool(w.call("is_point_walkable", p)), "landmark walkable: " + lm)
		var path: PackedVector2Array = w.get("navigator").find_path(_landmark_pos("hero_spawn"), p)
		assert_gt(path.size(), 0, "path from spawn to " + lm)
	# Hospital interior is blocked before gate opens, reachable after opening.
	assert_true(bool(w.get("quest").world_flags.get("hospital_open")) == false)
	var gate_open: bool = w.call("set_hospital_open", true)
	assert_true(gate_open)
	var boss_path: PackedVector2Array = w.get("navigator").find_path(_landmark_pos("hospital_gate"), _landmark_pos("boss_pos"))
	assert_gt(boss_path.size(), 0, "boss room reachable after gate opens")

func test_cover_blocks_line_of_sight() -> void:
	var w = _world(102)
	if w == null:
		assert_true(false, "RED")
		return
	var rects: Array = w.get("walls")
	assert_gt(rects.size(), 10)
	var r: Rect2 = rects[0]
	var a := Vector2(r.position.x - 45.0, r.get_center().y)
	var b := Vector2(r.end.x + 45.0, r.get_center().y)
	assert_false(bool(w.call("has_line_of_sight", a, b)), "solid cover blocks straight line")
	var c := Vector2(r.end.x + 80.0, r.end.y + 80.0)
	assert_true(bool(w.call("has_line_of_sight", a, c)) or bool(w.call("has_line_of_sight", b, c)), "open side has sight")

func test_npc_and_player_share_damage_rules() -> void:
	var w = _world(103)
	if w == null:
		assert_true(false, "RED")
		return
	var hero = w.call("find_actor_by_id", "hero")
	var enemy = w.call("find_actor_by_id", "wastes_gunner_1")
	if enemy == null:
		enemy = w.call("spawn_actor", "gunner", Vector2(1800, 2600), {"persistent_id": "test_gunner"})
	assert_not_null(hero)
	assert_not_null(enemy)
	var arm_before_h := float(hero.body.get_part("left_arm")["hp"])
	var arm_before_e := float(enemy.body.get_part("left_arm")["hp"])
	var r := RandomNumberGenerator.new()
	r.seed = 11
	var wrench: Dictionary = load(DATA_SCRIPT).weapon_def("wrench")
	# Apply exact same damage routine to both.
	var c = load(COMBAT_SCRIPT)
	for i in range(25):
		var res1: Dictionary = c.call("resolve_bodies", enemy, enemy.derive_now(), "bandit", 1.0, hero.body, hero.derive_now(), wrench, "left_arm", r, 20.0)
		if bool(res1["hit"]):
			break
	for i in range(25):
		var res2: Dictionary = c.call("resolve_bodies", hero, hero.derive_now(), "squad", 1.0, enemy.body, enemy.derive_now(), wrench, "left_arm", r, 20.0)
		if bool(res2["hit"]):
			break
	assert_lt(float(hero.body.get_part("left_arm")["hp"]), arm_before_h)
	assert_lt(float(enemy.body.get_part("left_arm")["hp"]), arm_before_e)

func test_tactical_pause_freezes_simulation() -> void:
	var w = _world(104)
	if w == null:
		assert_true(false, "RED")
		return
	var e = w.call("spawn_actor", "gunner", Vector2(1500, 2800), {"persistent_id": "pause_target"})
	e.position = Vector2(1500, 2800)
	e.ai_state = "patrol"
	var bleed_res: float = e.body.apply_bleed("left_arm", 3.0)
	assert_gt(bleed_res, 0.0)
	e.attack_cooldown = 1.5
	var pos_before: Vector2 = e.position
	var hp_before := float(e.body.get_part("left_arm")["hp"])
	for i in range(50):
		w.call("simulate", 0.0)
	assert_eq(e.position, pos_before)
	assert_almost_eq(float(e.body.get_part("left_arm")["hp"]), hp_before, 0.001)
	assert_almost_eq(float(e.attack_cooldown), 1.5, 0.001)
	w.call("simulate", 0.2)
	assert_lt(float(e.body.get_part("left_arm")["hp"]), hp_before)

func test_corpse_loot_and_key_delivery() -> void:
	var w = _world(105)
	if w == null:
		assert_true(false, "RED")
		return
	var e = w.call("spawn_actor", "gunner", Vector2(1700, 2700), {"persistent_id": "loot_corpse_test"})
	e.body.get_part("left_arm")["hp"] = 41.0
	var pre_hp := {}
	for s in GameDataScriptSlots():
		if not e.body.is_empty(s):
			pre_hp[s] = float(e.body.get_part(s)["hp"])
	e.body.call("receive_hit", "core", 9999.0, 999.0, "kinetic", RandomNumberGenerator.new())
	assert_true(bool(e.call("is_dead")), "core zero kills enemy")
	# Corpse loot generated at death includes intact-durability parts from corpse.
	var loot_list: Array = w.get("ground_loot")
	assert_gt(loot_list.size(), 0)
	var found_part := false
	for l in loot_list:
		var ps: Dictionary = l.get("part_slots", {})
		for item in l.get("items", []):
			var uid := String(item["uid"])
			if ps.has(uid):
				var slot := String(ps[uid])
				found_part = true
				assert_almost_eq(float(item["hp"]), float(pre_hp.get(slot, -1.0)), 0.01, "looted body part keeps its exact pre-death hp")
	assert_true(found_part, "corpse loot contains detachable body parts")
	# Captain key goes straight to squad inventory and quest flag updates.
	var captain = w.call("find_actor_by_id", "boss_captain")
	assert_not_null(captain)
	captain.body.call("receive_hit", "core", 99999.0, 9999.0, "kinetic", RandomNumberGenerator.new())
	assert_true(bool(captain.call("is_dead")))
	assert_true(bool(w.get("quest").flags["captain_key"]))
	assert_gte(int(w.call("party_item_count", "hospital_key")), 1)

func test_boss_phase_limb_and_core_flow() -> void:
	var w = _world(106)
	if w == null:
		assert_true(false, "RED")
		return
	var boss = w.call("find_actor_by_id", "boss_hefei")
	assert_not_null(boss)
	assert_eq(String(boss.combat_weapon()["id"]), "boss_cannon")
	# Break left arm -> heavy cannon unavailable, fallback arc weapon.
	boss.body.call("receive_hit", "left_arm", 9999.0, 999.0, "kinetic", _rng())
	assert_ne(String(boss.combat_weapon()["id"]), "boss_cannon", "destroyed arm disables heavy rivet cannon")
	boss.body.call("install_part", "left_arm", {"id": "part_industrial_left_arm", "hp": 140.0, "max_hp": 140.0})
	assert_eq(String(boss.combat_weapon()["id"]), "boss_cannon", "installing replacement arm restores heavy cannon")
	# Destroy torso -> downed, core exposed, shock slowed; destroy core -> quest flag + central core.
	boss.body.call("receive_hit", "torso", 99999.0, 9999.0, "kinetic", _rng())
	assert_true(bool(boss.body.is_downed()))
	assert_almost_eq(float(boss.body.get("shock_rate_mult")), 0.25, 0.001)
	boss.body.call("receive_hit", "core", 99999.0, 9999.0, "kinetic", _rng())
	assert_true(bool(boss.call("is_dead")))
	assert_true(bool(w.get("quest").flags["boss_defeated"]))
	assert_gte(int(w.call("party_item_count", "central_core")), 1)

func test_emergency_evacuation_recovers_downed_not_dead() -> void:
	var w = _world(107)
	if w == null:
		assert_true(false, "RED")
		return
	var hero = w.call("find_actor_by_id", "hero")
	var alan = w.call("find_actor_by_id", "recruit_alan")
	assert_true(bool(w.call("try_recruit", hero, "recruit_alan")["ok"]))
	hero.body.get_part("torso")["hp"] = 0.0
	alan.body.get_part("torso")["hp"] = 0.0
	# Kill a third non-party? Kill hero's core in second phase only; first check both recover.
	var scrap_before := int(w.call("get_wallet"))
	var r: Dictionary = w.call("emergency_evacuate")
	assert_true(bool(r["ok"]))
	assert_false(bool(hero.is_downed()))
	assert_false(bool(alan.is_downed()))
	assert_eq(int(w.call("get_wallet")), scrap_before - int(floor(scrap_before * 0.2)))
	assert_lt(hero.position.distance_to(_landmark_pos("base_terminal")), 600.0)
	# Now kill Alan permanently and down hero -> evacuation only saves living.
	alan.body.call("receive_hit", "core", 99999.0, 9999.0, "kinetic", _rng())
	hero.body.get_part("torso")["hp"] = 0.0
	var r2: Dictionary = w.call("emergency_evacuate")
	assert_true(bool(r2["ok"]))
	assert_true(bool(alan.is_dead()))
	assert_false(bool(hero.is_downed()))

func test_nonlinear_full_world_playthrough_and_save_restore() -> void:
	var w = _world(108)
	if w == null:
		assert_true(false, "RED")
		return
	var victories := [0]
	w.connect("victory_completed", func(): victories[0] += 1)
	var hero = w.call("find_actor_by_id", "hero")
	assert_true(bool(w.call("try_recruit", hero, "recruit_alan")["ok"]))
	# Interactions enforce distance: far away terminal interaction fails.
	hero.position = Vector2(3000, 3400)
	var far_res: Dictionary = w.call("interact_by_id", hero, "terminal_main")
	assert_false(bool(far_res["ok"]), "cannot repair terminal from far away")
	# 1. Repair terminal at terminal.
	hero.position = _landmark_pos("base_terminal") + Vector2(20, 0)
	assert_true(bool(w.call("interact_by_id", hero, "terminal_main")["ok"]))
	# 2. Power box.
	hero.position = _landmark_pos("power_box") + Vector2(20, 0)
	assert_true(bool(w.call("interact_by_id", hero, "power_box")["ok"]))
	# 3. Real combat pipeline against captain: use CombatResolver until dead.
	var captain = w.call("find_actor_by_id", "boss_captain")
	var rifle: Dictionary = load(DATA_SCRIPT).weapon_def("proto_rifle").duplicate(true)
	rifle["accuracy"] = 95.0
	rifle["ammo_per_shot"] = 0
	rifle["infinite_ammo"] = true
	hero.body.install_part("right_arm", {"id": "part_proto_right_arm", "hp": 135.0, "max_hp": 135.0})
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in range(200):
		if captain.is_dead():
			break
		load(COMBAT_SCRIPT).call("resolve_bodies", hero, hero.derive_now(), "squad", 1.0, captain.body, captain.derive_now(), rifle, "torso", rng, 100.0)
	assert_true(bool(captain.is_dead()), "captain dies from real damage pipeline")
	# 4. Gate + boss.
	hero.position = _landmark_pos("hospital_gate") + Vector2(0, 10)
	assert_true(bool(w.call("interact_by_id", hero, "hospital_gate")["ok"]))
	var boss = w.call("find_actor_by_id", "boss_hefei")
	for i in range(400):
		if boss.body.is_downed():
			break
		load(COMBAT_SCRIPT).call("resolve_bodies", hero, hero.derive_now(), "squad", 1.0, boss.body, boss.derive_now(), rifle, "torso", rng, 100.0)
	assert_true(bool(boss.body.is_downed()), "boss torso can be broken")
	for i in range(300):
		if boss.is_dead():
			break
		load(COMBAT_SCRIPT).call("resolve_bodies", hero, hero.derive_now(), "squad", 1.0, boss.body, boss.derive_now(), rifle, "core", rng, 80.0)
	assert_true(bool(boss.is_dead()), "boss core exposed and destroyed")
	# 5. Return terminal upload -> victory.
	hero.position = _landmark_pos("base_terminal") + Vector2(20, 0)
	var rv: Dictionary = w.call("interact_by_id", hero, "terminal_main")
	assert_true(bool(rv.get("victory", false)), str(rv))
	assert_eq(int(victories[0]), 1)

	# Save and restore world snapshot including bodies, positions, hospital state, dead bosses not respawned.
	var snapshot: Dictionary = w.call("capture_save_data")
	var restored_world = load(WORLD_SCRIPT).new()
	restored_world.auto_simulate = false
	add_child_autofree(restored_world)
	restored_world.call("build_new_game", "normal", 999, "Another")
	var ok_restore: bool = restored_world.call("restore_save_data", snapshot)
	assert_true(ok_restore)
	assert_true(bool(restored_world.get("quest").flags["central_core_installed"]))
	assert_eq(restored_world.call("find_actor_by_id", "boss_hefei"), null, "dead boss not respawned after load")
	var hero2 = restored_world.call("find_actor_by_id", "hero")
	assert_not_null(hero2)
	assert_almost_eq(hero2.position.distance_to(hero.position), 0.0, 1.0)

func GameDataScriptSlots() -> Array:
	return ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg", "core"]

func _rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = 321
	return r
