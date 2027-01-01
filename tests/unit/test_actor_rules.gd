extends GutTest

const ACTOR_SCRIPT := "res://scripts/actors/unit_actor.gd"

func _actor(arch_id: String = "hero", pid: String = "hero") -> Variant:
	if not ResourceLoader.exists(ACTOR_SCRIPT):
		return null
	var a = load(ACTOR_SCRIPT).new()
	a.call("setup_from_archetype", arch_id, pid, {})
	add_child_autofree(a)
	return a

func _total_ammo(a: Variant) -> int:
	return int(a.get("ammo_loaded")) + int(a.inventory.count_id("ammo"))

func test_reload_ammo_and_empty_fallback_to_fists() -> void:
	var a = _actor()
	if a == null:
		assert_true(false, "RED: UnitActor missing")
		return
	# Equip pistol from starter backpack; wrench was equipped initially.
	var pistol_uid := ""
	for e in a.inventory.get("entries"):
		if String(e["id"]) == "pistol":
			pistol_uid = String(e["uid"])
	assert_true(pistol_uid != "", "starter pistol present")
	var ammo_before := int(a.inventory.count_id("ammo"))
	assert_true(bool(a.call("equip_weapon_from_inventory", pistol_uid)))
	# Unloaded mag -> start reload, finish reload consumes magazine rounds from bag.
	a.call("start_reload")
	assert_gt(float(a.get("reload_timer")), 0.0)
	a.call("tick_combat_timers", 3.0)
	assert_eq(float(a.get("reload_timer")), 0.0)
	assert_gt(int(a.get("ammo_loaded")), 0)
	var total_after_load := _total_ammo(a)
	assert_eq(total_after_load, ammo_before, "loading magazine never creates ammo")

	# Empty bag and empty mag falls back to fists rather than permanent inability to fight.
	a.set("ammo_loaded", 0)
	a.inventory.call("remove_item", "ammo", int(a.inventory.count_id("ammo")))
	var shot: Dictionary = a.call("prepare_shot")
	assert_false(bool(shot.get("reload_started", false)))
	assert_true(bool(shot.get("use_fallback_melee", false)), "no ammo uses melee fallback")
	assert_eq(String(shot.get("weapon", {}).get("id", "")), "fists")

	# With ammo loaded, prepare_shot deducts ammo_per_shot from magazine.
	a.inventory.call("add_item", "ammo", 30)
	a.call("start_reload")
	a.call("tick_combat_timers", 3.0)
	var loaded_before := int(a.get("ammo_loaded"))
	var bag_before := int(a.inventory.count_id("ammo"))
	var shot2: Dictionary = a.call("prepare_shot")
	assert_true(bool(shot2.get("can_fire", false)))
	assert_false(bool(shot2.get("use_fallback_melee", true)))
	assert_eq(loaded_before - int(a.get("ammo_loaded")), int(shot2["ammo_spent"]))
	assert_eq(int(a.inventory.count_id("ammo")), bag_before, "shots spend magazine not bag directly")

func test_weapon_swap_no_ammo_dup() -> void:
	var a = _actor()
	if a == null:
		assert_true(false, "RED")
		return
	a.inventory.call("add_item", "rifle", 1)
	a.inventory.call("add_item", "ammo", 100)
	var pistol_uid := ""
	var rifle_uid := ""
	for e in a.inventory.get("entries"):
		if String(e["id"]) == "pistol":
			pistol_uid = String(e["uid"])
		elif String(e["id"]) == "rifle":
			rifle_uid = String(e["uid"])
	a.call("equip_weapon_from_inventory", pistol_uid)
	a.call("start_reload")
	a.call("tick_combat_timers", 3.0)
	var before := _total_ammo(a)
	# Swap to rifle; old pistol returns with loaded ammo returned to bag.
	a.call("equip_weapon_from_inventory", rifle_uid)
	a.call("tick_combat_timers", 3.0)
	assert_eq(_total_ammo(a), before, "repeated swaps never duplicate ammo")
	var count_weapons := 0
	for e in a.inventory.get("entries"):
		if load("res://scripts/core/game_data.gd").item_kind(String(e["id"])) == "weapon":
			count_weapons += 1
	assert_eq(count_weapons, 2, "both non-equipped weapons exist in backpack or equipped exactly once")

func test_pulse_cooldown_and_carry_rules() -> void:
	var a = _actor("hero", "a")
	if a == null:
		assert_true(false, "RED")
		return
	assert_true(bool(a.call("try_start_pulse")))
	assert_false(bool(a.call("try_start_pulse")), "pulse cannot trigger twice during cooldown")
	a.call("tick_combat_timers", 11.0)
	assert_true(bool(a.call("try_start_pulse")), "pulse available after cooldown")

	# Build second downed teammate within carry range.
	var ally = _actor("companion_alan", "ally1")
	ally.set("position", Vector2(20, 0))
	ally.body.get_part("torso")["hp"] = 0.0
	assert_true(bool(ally.body.is_downed()))
	assert_true(bool(a.call("start_carry", ally)))
	assert_eq(a.get("carried_actor"), ally)
	a.set("position", Vector2(120, 80))
	a.call("sync_carried_position")
	assert_eq(ally.get("position"), Vector2(120, 68))
	assert_true(bool(a.call("stop_carry")))
	assert_eq(a.get("carried_actor"), null)
	# Dead actor cannot be carried.
	ally.body.get_part("core")["hp"] = 0.0
	assert_false(bool(a.call("start_carry", ally)))
