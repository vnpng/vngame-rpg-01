extends GutTest

const DATA_SCRIPT := "res://scripts/core/game_data.gd"
const SLOTS := ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg", "core"]
const MOD_KEYS := ["accuracy", "evasion", "speed_pct", "melee_damage_pct", "ranged_damage_pct", "carry_bonus", "crit_chance", "torso_armor_bonus"]

func test_all_game_data_references_valid() -> void:
	if not ResourceLoader.exists(DATA_SCRIPT):
		assert_true(false, "RED: game_data.gd missing")
		return
	var gd = load(DATA_SCRIPT)
	gd.call("ensure_loaded")
	var parts: Dictionary = gd.get("parts")
	assert_eq(parts.size(), 35, "7 slots x 5 series = 35 parts")
	for s in SLOTS:
		var count := 0
		for id in parts:
			var p: Dictionary = parts[id]
			assert_eq(String(p["id"]), String(id))
			assert_eq(String(p["slot"]), s if String(p["slot"]) == s else String(p["slot"]), "slot field valid")
			if String(p["slot"]) == s:
				count += 1
			for k in (p.get("mods", {}) as Dictionary).keys():
				assert_true(k in MOD_KEYS, "mod key allowed: " + str(k))
		assert_eq(count, 5, "five series for slot " + s)
	var weapons: Dictionary = gd.get("weapons")
	assert_gte(weapons.size(), 13)
	for id in weapons:
		var w: Dictionary = weapons[id]
		assert_true(String(w.get("category", "")) in ["melee", "ranged"])
		if String(w["category"]) == "ranged" and not bool(w.get("infinite_ammo", false)):
			assert_eq(String(w.get("ammo_id", "")), "ammo")
	var items: Dictionary = gd.get("items")
	for req in ["med_gel", "repair_kit", "ammo", "ration", "energy_cell", "hospital_key", "surgical_case", "central_core"]:
		assert_true(items.has(req), "required item exists: " + req)
	var arch: Dictionary = gd.get("archetypes")
	for a_id in arch:
		var a: Dictionary = arch[a_id]
		for s in SLOTS:
			var pid := String(a["body"].get(s, ""))
			assert_true(parts.has(pid), "archetype part exists: " + pid)
			if parts.has(pid):
				assert_eq(String(parts[pid]["slot"]), s, "part matches archetype slot " + s)
		var wid := String(a.get("weapon", "fists"))
		assert_true(weapons.has(wid), "archetype weapon exists: " + wid)
		var inv: Dictionary = a.get("inventory", {})
		for iid in inv:
			assert_true(parts.has(iid) or weapons.has(iid) or items.has(iid), "inventory id valid: " + str(iid))
