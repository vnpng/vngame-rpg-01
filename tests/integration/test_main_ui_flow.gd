extends GutTest

func _main() -> Variant:
	if not ResourceLoader.exists("res://scenes/main.tscn"):
		return null
	var packed := load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		return null
	var inst := packed.instantiate()
	add_child_autofree(inst)
	if inst.has_method("start_new_game"):
		return inst
	for c in inst.get_children():
		if c.has_method("start_new_game"):
			return c
	return inst

func _btn_by_name(node: Node, pattern: String) -> Button:
	for b in node.find_children(pattern, "Button", true, false):
		return b as Button
	return null

func _cleanup_saves() -> void:
	for p in ["user://saves/slot_1.json", "user://saves/slot_1.json.bak", "user://saves/slot_1.json.tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

func test_main_assembly_trade_save_load_via_real_buttons() -> void:
	var m = _main()
	if m == null:
		assert_true(false, "RED: main scene or main.gd missing")
		return
	_cleanup_saves()
	m.call("start_new_game", "normal", 777, "试玩者")
	await get_tree().process_frame
	await get_tree().process_frame
	var world = m.get("world")
	var hero = world.call("find_actor_by_id", "hero")
	assert_eq(String(hero.body.get_part("left_arm")["id"]), "part_flesh_left_arm")

	# 1. Assembly modal button flow installs spare scrap arm.
	m.call("open_assembly_modal")
	await get_tree().process_frame
	var modal = m.get("modal")
	assert_not_null(modal)
	var slot_btn := modal.find_child("AsmSlot_left_arm", true, false) as Button
	assert_not_null(slot_btn)
	slot_btn.emit_signal("pressed")
	await get_tree().process_frame
	await get_tree().process_frame
	var part_btn := _btn_by_name(modal, "AsmPart_*")
	assert_not_null(part_btn)
	part_btn.emit_signal("pressed")
	await get_tree().process_frame
	var confirm := modal.find_child("AssembleConfirm", true, false) as Button
	assert_not_null(confirm)
	assert_false(confirm.disabled)
	confirm.emit_signal("pressed")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(String(hero.body.get_part("left_arm")["id"]), "part_scrap_left_arm", "UI button click replaced hero left arm")
	assert_gte(int(hero.inventory.count_id("part_flesh_left_arm")), 1, "old flesh arm returned to backpack")
	m.call("handle_escape")
	assert_false(bool(modal.call("is_open")))
	assert_false(bool(get_node("/root/GameState").get("modal_blocking")))

	# 2. Trade buy button click buys med gel and deducts scrap.
	hero.set("position", (world.call("find_actor_by_id", "npc_merchant").get("position") as Vector2) + Vector2(30, 0))
	m.call("open_trade_modal")
	await get_tree().process_frame
	var gel_uid := ""
	for st in world.call("get_shop_stock"):
		if String(st["id"]) == "med_gel":
			gel_uid = String(st["uid"])
			break
	assert_true(gel_uid != "")
	var gel_buy_btn := modal.find_child("Buy_" + gel_uid, true, false) as Button
	assert_not_null(gel_buy_btn)
	var gel_before := int(hero.inventory.count_id("med_gel"))
	var scrap_before := int(world.call("get_wallet"))
	gel_buy_btn.emit_signal("pressed")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(int(hero.inventory.count_id("med_gel")), gel_before + 1, "clicking Buy adds one med gel")
	assert_lt(int(world.call("get_wallet")), scrap_before, "buying deducts shared scrap")
	m.call("handle_escape")

	# 3. Save slot 1 -> alter HP -> load slot 1 restores exact HP.
	hero.body.get_part("right_arm")["hp"] = 21.0
	assert_true(bool(m.call("save_to_slot", 1)))
	hero.body.get_part("right_arm")["hp"] = 66.0
	assert_true(bool(m.call("load_from_slot", 1)))
	await get_tree().process_frame
	var hero_after = world.call("find_actor_by_id", "hero")
	assert_almost_eq(float(hero_after.body.get_part("right_arm")["hp"]), 21.0, 0.01, "load restores body durability")
	assert_eq(String(hero_after.get("display_name")), "试玩者")
	_cleanup_saves()
