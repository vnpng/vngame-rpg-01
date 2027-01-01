extends GutTest

const INV_SCRIPT := "res://scripts/core/inventory_component.gd"

func _inv() -> Variant:
	if not ResourceLoader.exists(INV_SCRIPT):
		return null
	var node = load(INV_SCRIPT).new()
	autofree(node)
	return node

func test_stack_consumables_but_not_parts() -> void:
	var inv = _inv()
	if inv == null:
		assert_true(false, "RED: InventoryComponent missing")
		return
	inv.call("add_item", "med_gel", 3)
	inv.call("add_item", "med_gel", 2)
	assert_eq(inv.call("count_id", "med_gel"), 5)
	assert_eq((inv.get("entries") as Array).size(), 1, "stackables merge")
	inv.call("add_item", "part_scrap_left_arm", 2)
	inv.call("add_item", "part_scrap_left_arm", 1)
	assert_eq((inv.get("entries") as Array).size(), 4, "parts never stack with one another")

func test_part_hp_preserved_on_remove_add() -> void:
	var inv = _inv()
	if inv == null:
		assert_true(false, "RED")
		return
	inv.call("add_item", "part_agile_right_leg", 1, 61.5)
	var entries: Array = inv.get("entries")
	assert_almost_eq(float(entries[0]["hp"]), 61.5, 0.001)
	var uid := String(entries[0]["uid"])
	var taken: Dictionary = inv.call("take_entry", uid)
	assert_eq(inv.call("count_id", "part_agile_right_leg"), 0)
	inv.call("add_item", taken["id"], 1, taken["hp"])
	var after: Array = inv.get("entries")
	assert_almost_eq(float(after[0]["hp"]), 61.5, 0.001, "removed and re-added part keeps durability")

func test_remove_item_atomic_when_insufficient() -> void:
	var inv = _inv()
	if inv == null:
		assert_true(false, "RED")
		return
	inv.call("add_item", "ammo", 20)
	inv.call("add_item", "ammo", 15)
	var ok1: bool = inv.call("remove_item", "ammo", 30)
	assert_true(ok1)
	var before := int(inv.call("count_id", "ammo"))
	assert_eq(before, 5)
	var ok2: bool = inv.call("remove_item", "ammo", 6)
	assert_false(ok2, "cannot over-consume ammo")
	assert_eq(int(inv.call("count_id", "ammo")), 5, "failed consume leaves stack untouched")

func test_weight_calculation() -> void:
	var inv = _inv()
	if inv == null:
		assert_true(false, "RED")
		return
	inv.call("add_item", "ammo", 100)
	inv.call("add_item", "part_scrap_left_arm", 1)
	var expected := 100.0 * 0.04 + 7.0
	assert_almost_eq(float(inv.call("total_weight")), expected, 0.01)
