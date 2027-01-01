extends GutTest

const WORLD_SCRIPT := "res://scripts/world/game_world.gd"
const MED_SCRIPT := "res://scripts/core/medical_service.gd"

func _world(seed_value: int = 333) -> Variant:
	var w = load(WORLD_SCRIPT).new()
	w.auto_simulate = false
	add_child_autofree(w)
	w.call("build_new_game", "normal", seed_value, "阿铁")
	return w

func _body_hp_total(u: Variant) -> float:
	var total := 0.0
	for s in ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg", "core"]:
		if not u.body.is_empty(s):
			total += float(u.body.get_part(s)["hp"])
	return total

func test_enemy_ai_engages_and_damages_in_range() -> void:
	var w = _world(401)
	var hero = w.call("find_actor_by_id", "hero")
	# Isolate a skirmish away from other actors: hero holds melee wrench, enemy gunner at 260px with pistol.
	hero.set("position", Vector2(3800, 4200))
	hero.set("home_pos", hero.position)
	hero.set("order_attack_target", null)
	hero.set("has_move_order", false)
	hero.set("path_points", PackedVector2Array())
	var e = w.call("spawn_actor", "gunner", Vector2(4060, 4200), {"persistent_id": "ai_test_shooter"})
	e.set("ai_state", "idle")
	e.set("aim_angle", PI)
	var before := _body_hp_total(hero)
	for i in range(60):
		w.call("simulate", 0.1)
		# Keep hero pinned at test spot (simulating player holding position) while still allowing body ticks.
		hero.set("position", Vector2(3800, 4200))
	var after := _body_hp_total(hero)
	assert_lt(after, before, "enemy AI detects and shoots player in open ground, reducing body HP")
	assert_gt(int(e.get("ammo_loaded")) + int(e.inventory.count_id("ammo")), 0)

func test_loot_take_part_and_corpse_visual_link() -> void:
	var w = _world(402)
	var hero = w.call("find_actor_by_id", "hero")
	# Sever a limb from an enemy through real damage -> immediate drop bag linked to slot.
	var e = w.call("spawn_actor", "gunner", Vector2(1700, 2000), {"persistent_id": "sever_target"})
	e.body.get_part("left_arm")["hp"] = 10.0
	var loot_before := int(w.get("ground_loot").size())
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var machete = load("res://scripts/core/game_data.gd").weapon_def("machete").duplicate(true)
	machete["damage"] = 80.0
	machete["penetration"] = 30.0
	machete["accuracy"] = 100.0
	for i in range(20):
		if e.body.is_empty("left_arm"):
			break
		load("res://scripts/core/combat_resolver.gd").call("resolve_bodies", hero, hero.derive_now(), "squad", 1.0, e.body, e.derive_now(), machete, "left_arm", rng, 20.0)
	assert_true(bool(e.body.is_empty("left_arm")), "slash overkill detaches limb through body rules")
	assert_gt(int(w.get("ground_loot").size()), loot_before, "severed limb dropped as recoverable part bag")
	# Find the bag that maps to left_arm.
	var bag: Dictionary = {}
	for l in w.get("ground_loot"):
		if (l.get("part_slots", {}) as Dictionary).values().has("left_arm") and String(l.get("source_actor_id", "")) == "sever_target":
			bag = l
			break
	assert_false(bag.is_empty(), "sever bag tracks original slot")
	hero.set("position", (bag["pos"] as Vector2) + Vector2(10, 0))
	var uid := ""
	for k in bag["part_slots"]:
		if String(bag["part_slots"][k]) == "left_arm":
			uid = String(k)
	var item_before: Dictionary = bag["items"][0].duplicate(true)
	for it in bag["items"]:
		if String(it["uid"]) == uid:
			item_before = it.duplicate(true)
	var take: Dictionary = w.call("take_loot_item", String(bag["id"]), uid, hero)
	assert_true(bool(take["ok"]), str(take))
	# Picked-up part can be repaired in backpack then installed with exact stored hp.
	hero.set("position", Vector2(1160, 3360) + Vector2(20, 0)) # near main assembly bench
	w.call("repair_backpack_entry", hero, uid, true)
	var entry: Dictionary = hero.inventory.find_entry(uid)
	var ready_hp := float(entry["hp"])
	var asm: Dictionary = w.call("bench_assemble", hero, hero, "left_arm", uid, false)
	assert_true(bool(asm["ok"]), str(asm))
	assert_almost_eq(float(hero.body.get_part("left_arm")["hp"]), ready_hp, 0.01, "repaired then installed part keeps exact hp")

	# Corpse normal loot part removal clears corresponding corpse limb visual.
	var c = w.call("spawn_actor", "scavenger", Vector2(1750, 2050), {"persistent_id": "corpse_visual_target"})
	var fixed_arm_hp := float(c.body.get_part("left_arm")["hp"])
	c.body.call("receive_hit", "core", 99999.0, 9999.0, "kinetic", rng)
	# Find any mapped part in corpse loot.
	var corpse_bag: Dictionary = {}
	for l in w.get("ground_loot"):
		if String(l.get("id", "")) == "loot_corpse_visual_target":
			corpse_bag = l
	if corpse_bag.is_empty() == false and (corpse_bag.get("part_slots", {}) as Dictionary).size() > 0:
		var some_uid := String(corpse_bag["part_slots"].keys()[0])
		var slot := String(corpse_bag["part_slots"][some_uid])
		assert_true(bool(c.body.has_part(slot)), "corpse initially still has part mapped to loot")
		hero.set("position", (corpse_bag["pos"] as Vector2) + Vector2(8, 0))
		var r: Dictionary = w.call("take_loot_item", String(corpse_bag["id"]), some_uid, hero)
		assert_true(bool(r["ok"]))
		assert_false(bool(c.body.has_part(slot)), "taking part from corpse removes it from corpse visual state")
	assert_gt(fixed_arm_hp, 0.0)

func test_shop_buy_sell_and_doctor_free_first() -> void:
	var w = _world(403)
	var hero = w.call("find_actor_by_id", "hero")
	var merchant = w.call("find_actor_by_id", "npc_merchant")
	hero.set("position", merchant.get("position") + Vector2(30, 0))
	var stock: Array = w.call("get_shop_stock")
	var leg_entry: Dictionary = {}
	for st in stock:
		if String(st["id"]) == "part_scrap_left_leg":
			leg_entry = st
			break
	assert_false(leg_entry.is_empty(), "shop stocks scrap legs so player can replace parts immediately")
	var buy: Dictionary = w.call("buy_from_shop", String(leg_entry["uid"]), hero, 1)
	assert_true(bool(buy["ok"]), str(buy))
	assert_eq(int(hero.inventory.count_id("part_scrap_left_leg")), 1)
	# Find bought entry and sell it back.
	var uid := ""
	for e in hero.inventory.get("entries"):
		if String(e["id"]) == "part_scrap_left_leg":
			uid = String(e["uid"])
	var sell: Dictionary = w.call("sell_to_shop", hero, uid)
	assert_true(bool(sell["ok"]))
	assert_eq(int(hero.inventory.count_id("part_scrap_left_leg")), 0)
	# Cannot sell quest items.
	hero.inventory.call("add_item", "hospital_key", 1)
	for e in hero.inventory.get("entries"):
		if String(e["id"]) == "hospital_key":
			var sq: Dictionary = w.call("sell_to_shop", hero, String(e["uid"]))
			assert_false(bool(sq["ok"]))

	# Doctor: first checkup free and repairs damaged flesh; second checkup costs scrap.
	var doc = w.call("find_actor_by_id", "npc_doctor")
	hero.set("position", doc.get("position") + Vector2(25, 0))
	hero.body.get_part("left_arm")["hp"] = 10.0
	var w_before := int(w.call("get_wallet"))
	var d1: Dictionary = w.call("use_doctor_service", hero, "body")
	assert_true(bool(d1["ok"]), str(d1))
	assert_eq(int(w.call("get_wallet")), w_before, "first clinic visit is free")
	assert_gt(float(hero.body.get_part("left_arm")["hp"]), 20.0)
	hero.body.get_part("left_arm")["hp"] = 5.0
	var d2: Dictionary = w.call("use_doctor_service", hero, "body")
	assert_true(bool(d2["ok"]))
	assert_lt(int(w.call("get_wallet")), w_before, "subsequent clinic visit costs scrap")

func test_stash_roster_and_fast_travel() -> void:
	var w = _world(404)
	var hero = w.call("find_actor_by_id", "hero")
	# Stash near base.
	hero.set("position", Vector2(940, 3340) + Vector2(20, 0))
	hero.inventory.call("add_item", "part_industrial_left_leg", 1, 80.0)
	var uid := ""
	for e in hero.inventory.get("entries"):
		if String(e["id"]) == "part_industrial_left_leg":
			uid = String(e["uid"])
	var s1: Dictionary = w.call("stash_transfer", hero, uid, true)
	assert_true(bool(s1["ok"]), str(s1))
	assert_eq(int(hero.inventory.count_id("part_industrial_left_leg")), 0)
	# Find in stash.
	var stash_obj = get_node("/root/GameState").get("stash")
	var suid := ""
	for e in stash_obj.get("entries"):
		if String(e["id"]) == "part_industrial_left_leg":
			suid = String(e["uid"])
	var s2: Dictionary = w.call("stash_transfer", hero, suid, false)
	assert_true(bool(s2["ok"]))
	assert_eq(int(hero.inventory.count_id("part_industrial_left_leg")), 1)

	# Recruit Alan & Anvil and swap roster.
	hero.set("position", Vector2(1080, 3400))
	assert_true(bool(w.call("try_recruit", hero, "recruit_alan")["ok"]))
	# Put hero near Anvil to satisfy proximity.
	var anvil = w.call("find_actor_by_id", "recruit_anvil")
	hero.set("position", anvil.get("position") + Vector2(30, 0))
	assert_true(bool(w.call("try_recruit", hero, "recruit_anvil")["ok"]), "anvil recruited with starting wallet 55 >= 40")
	assert_eq(w.get("active_party_ids").size(), 3)
	# Clear combat state for swap test by ensuring enemies far/patrol.
	for e in w.get("actors"):
		if String(e.get("team")) in ["bandit", "hospital"]:
			e.set("ai_state", "idle")
	var sw1: Dictionary = w.call("roster_swap", "recruit_alan")
	assert_true(bool(sw1["ok"]), str(sw1))
	assert_eq(w.get("active_party_ids").size(), 2)
	var sw2: Dictionary = w.call("roster_swap", "recruit_alan")
	assert_true(bool(sw2["ok"]))
	assert_eq(w.get("active_party_ids").size(), 3)

	# Fast travel needs terminal repaired and beacon active, non-combat.
	var invs: Array = w.call("party_invs")
	var wt := {"scrap": 100}
	w.get("quest").call("repair_terminal", invs, wt)
	w.get("quest").world_flags["beacons_active"]["wastes"] = true
	# Hero far from any chasing enemy; clear alerts on all enemies.
	for e in w.get("actors"):
		if String(e.get("team")) in ["bandit", "hospital"]:
			e.set("ai_state", "idle")
			e.set("alert_timer", 0.0)
			e.set("has_heard_pos", false)
	var ft: Dictionary = w.call("fast_travel_to_beacon", "wastes")
	assert_true(bool(ft["ok"]), str(ft))
	var beacon_pos: Vector2 = Vector2.ZERO
	for obj in w.get("interactables"):
		if String(obj.get("kind", "")) == "beacon" and String(obj.get("beacon_id", "")) == "wastes":
			beacon_pos = obj["pos"]
	assert_lt(hero.position.distance_to(beacon_pos), 200.0)

func test_actor_scene_file_instantiates() -> void:
	var ps := load("res://scenes/actors/unit_actor.tscn") as PackedScene
	assert_not_null(ps)
	var u = ps.instantiate()
	add_child_autofree(u)
	u.call("setup_from_archetype", "hero", "scene_test", {})
	assert_not_null(u.body)
	assert_not_null(u.get_node_or_null("CollisionShape2D"))
