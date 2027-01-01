extends GutTest

const QUEST_SCRIPT := "res://scripts/core/quest_manager.gd"
const INV_SCRIPT := "res://scripts/core/inventory_component.gd"

func _q() -> Variant:
	if not ResourceLoader.exists(QUEST_SCRIPT):
		return null
	var q = load(QUEST_SCRIPT).new()
	autofree(q)
	return q

func _inv() -> Variant:
	var i = load(INV_SCRIPT).new()
	autofree(i)
	return i

func test_initial_objective_and_repair_terminal() -> void:
	var q = _q()
	if q == null:
		assert_true(false, "RED: QuestManager missing")
		return
	assert_eq(int(q.call("main_step_index")), 0)
	var inv = _inv()
	inv.call("add_item", "repair_kit", 1)
	var wallet := {"scrap": 10}
	var r: Dictionary = q.call("repair_terminal", [inv], wallet)
	assert_true(bool(r["ok"]), str(r))
	assert_eq(int(r["xp"]), 80)
	assert_true(bool(q.get("flags")["terminal_on"]))
	var again: Dictionary = q.call("repair_terminal", [inv], wallet)
	assert_false(bool(again["ok"]))
	assert_eq(int(again["xp"]), 0)

func test_nonlinear_main_quest_to_victory() -> void:
	var q = _q()
	if q == null:
		assert_true(false, "RED: QuestManager missing")
		return
	var inv = _inv()
	var wallet := {"scrap": 100}
	# Out of order: kill boss requires key in real world, but simulate captain -> boss -> power -> terminal -> upload order variations.
	# 1. Kill captain before repairing terminal or finding power component.
	var rk: Dictionary = q.call("on_enemy_killed", {"id": "captain", "name": "赤锈队长", "team": "bandit", "ai_style": "captain", "xp": 180}, "boss_captain", [inv])
	assert_true(bool(rk.get("milestone_hit", false)))
	assert_eq(int(inv.call("count_id", "hospital_key")), 1, "key granted immediately to squad bag")
	# 2. Open gate without consuming key.
	var rg: Dictionary = q.call("open_hospital_gate", [inv])
	assert_true(bool(rg["ok"]))
	assert_eq(int(inv.call("count_id", "hospital_key")), 1, "key is not consumed")
	# 3. Kill boss early -> boss_defeated flag and central core item granted once.
	var rb: Dictionary = q.call("on_enemy_killed", {"id": "boss", "name": "装配监工·赫菲", "team": "hospital", "ai_style": "boss", "xp": 600}, "boss_hefei", [inv])
	assert_eq(int(rb.get("xp", -1)), 600)
	assert_eq(int(inv.call("count_id", "central_core")), 1)
	var rb2: Dictionary = q.call("on_enemy_killed", {"id": "boss", "team": "hospital", "ai_style": "boss", "xp": 600}, "boss_hefei", [inv])
	assert_eq(int(rb2.get("xp", 0)), 0, "boss reward not granted twice")
	# 4. Still objectives are terminal and power, not stuck on boss.
	assert_eq(String(q.call("current_objective").get("key", "")), "terminal_on")
	inv.call("add_item", "repair_kit", 1)
	q.call("repair_terminal", [inv], wallet)
	assert_eq(String(q.call("current_objective").get("key", "")), "power_installed")
	# Key items held by another teammate's bag are still usable (shared squad access).
	var teammate_inv = _inv()
	teammate_inv.call("add_item", "energy_cell", 1)
	var rp: Dictionary = q.call("power_component_found", [inv, teammate_inv])
	assert_true(bool(rp["ok"]))
	assert_eq(String(q.call("current_objective").get("key", "")), "central_core_installed")
	var rv: Dictionary = q.call("upload_central_core", [inv, teammate_inv])
	assert_true(bool(rv["ok"]), str(rv))
	assert_true(bool(q.call("is_main_complete")))
	assert_eq(String(q.call("current_objective").get("key", "")), "free_explore")

func test_side_quests_and_persistence() -> void:
	var q = _q()
	var inv = _inv()
	var wallet := {"scrap": 10}
	# Bounty tracks cumulative bandit kills even before formal turn-in.
	for i in range(5):
		q.call("on_enemy_killed", {"id": "gunner", "team": "bandit", "ai_style": "gunner", "xp": 38}, "e" + str(i), [inv])
	var b: Dictionary = q.call("deliver_camp_bounty", true, [inv], wallet)
	assert_true(bool(b["ok"]), str(b))
	assert_eq(int(wallet["scrap"]), 90)
	assert_true(bool(q.get("world_flags")["merchant_discount"]))
	assert_eq(int(b["xp"]), 140)

	# Lingqi rescue restores body and grants availability once.
	var lb = load("res://scripts/core/body_component.gd").new()
	lb.call("setup", {})
	lb.get_part("torso")["hp"] = 0.0
	lb.get_part("left_leg")["hp"] = 0.0
	autofree(lb)
	var lr: Dictionary = q.call("rescue_lingqi", true, lb)
	assert_true(bool(lr["ok"]))
	assert_false(bool(lb.call("is_downed")))
	assert_false(bool(lb.call("is_destroyed", "left_leg")))
	assert_true(bool(q.get("world_flags")["lingqi_rescued"]))

	# Medic box delivery consumes item and gives supplies/discount.
	inv.call("add_item", "surgical_case", 1)
	var md: Dictionary = q.call("deliver_medic_box", [inv], true)
	assert_true(bool(md["ok"]))
	assert_eq(int(inv.call("count_id", "surgical_case")), 0)
	assert_gte(int(inv.call("count_id", "med_gel")), 3)
	assert_true(bool(q.get("world_flags")["doctor_discount"]))

	var data: Dictionary = q.call("serialize")
	var q2 = _q()
	q2.call("deserialize", data)
	assert_true(bool(q2.call("is_side_done", "medic_box")))
	assert_true(bool(q2.call("is_side_done", "camp_bounty")))
	assert_true(bool(q2.call("is_side_done", "rescue_lingqi")))
	assert_eq(int(q2.get("stats")["bandit_kills_total"]), 5)
