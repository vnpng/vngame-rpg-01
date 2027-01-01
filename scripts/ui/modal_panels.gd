extends RefCounted

var modal: Node = null

func build(kind: String) -> void:
	if modal == null:
		return
	var body: VBoxContainer = modal.get("_body_box")
	if body == null:
		return
	match kind:
		"assembly":
			_build_assembly(body)
		"trade":
			_build_trade(body)
		"doctor":
			_build_doctor(body)
		"recruit":
			_build_recruit(body)
		"loot":
			_build_loot(body)
		"stash":
			_build_stash(body)
		"map":
			_build_map(body)

func _btn(parent: Node, text: String, name: String, action: String, payload: Dictionary = {}, kind: String = "normal", h: float = 30.0) -> Button:
	var U = load("res://scripts/ui/ui_theme.gd")
	var b := U.make_button(text, name, kind, h)
	b.pressed.connect(Callable(modal, "_emit_action").bind(action, payload.duplicate(true)))
	parent.add_child(b)
	return b

func _label(parent: Node, text: String, size: int = 13, col: Color = Color.WHITE) -> Label:
	var U = load("res://scripts/ui/ui_theme.gd")
	var l := U.make_label(text, size, col)
	parent.add_child(l)
	return l

func _build_assembly(parent: VBoxContainer) -> void:
	var world = modal.get("world")
	if world == null:
		return
	var op = world.call("get_selected_actor")
	if op == null:
		_label(parent, "没有可操作的角色", 14, Color.RED)
		return
	var slot: String = modal.get("asm_slot")
	var unit_id: String = modal.get("asm_unit_id")
	if unit_id == "":
		unit_id = str(op.get("persistent_id"))
	var target = world.call("find_actor_by_id", unit_id) if unit_id != str(op.get("persistent_id")) else op
	if target == null:
		target = op

	var near_bench := bool(world.call("is_near_assembly_bench", op.get("position")))
	_label(parent, "装配台 · " + str(target.get("display_name")), 16, Color.CYAN)
	if not near_bench:
		_label(parent, "⚠ 距离装配台过远，无法执行安装/修复", 12, Color.ORANGE)

	var slots := ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg", "core"]
	var slot_box := HBoxContainer.new()
	parent.add_child(slot_box)
	for s in slots:
		var b := _btn(slot_box, s, "asm_slot_" + s, "select_asm_slot", {"slot": s}, "flat", 36)
		if s == slot:
			b.add_theme_color_override("font_color", Color.CYAN)

	var body: Node = target.get("body")
	if body != null:
		var slot_info: Dictionary = body.slot_info(slot)
		_label(parent, slot + ": " + str(slot_info.get("name", "")), 13, Color.WHITE)
		_label(parent, "耐久: " + str(slot_info.get("hp", 0)) + "/" + str(slot_info.get("max_hp", 0)), 12, Color(0.8, 0.8, 0.8))

	var inv: Node = op.get("inventory")
	if inv != null:
		var items: Array = inv.call("get_part_items_for_slot", slot)
		if items.size() == 0:
			_label(parent, "背包中没有" + slot + "部件", 12, Color(0.6, 0.6, 0.6))
		else:
			for item in items:
				var uid: String = str(item.get("uid"))
				var name: String = str(item.get("name"))
				var hp: int = int(item.get("hp"))
				var selected_uid: String = modal.get("asm_selected_uid")
				var btn_kind := "accent" if uid == selected_uid else "normal"
				var b := _btn(parent, name + " (" + str(hp) + "HP)", "asm_item_" + uid, "select_asm_item", {"uid": uid}, btn_kind, 32)

	if near_bench:
		var selected_uid: String = modal.get("asm_selected_uid")
		if selected_uid != "":
			_btn(parent, "安装到 " + slot, "asm_install", "assemble", {"uid": selected_uid, "slot": slot, "unit_id": unit_id}, "accent", 40)
			_btn(parent, "修复当前部件", "asm_repair", "bench_repair", {"slot": slot, "unit_id": unit_id}, "normal", 36)
		else:
			_btn(parent, "修复当前部件", "asm_repair", "bench_repair", {"slot": slot, "unit_id": unit_id}, "normal", 36)

func _build_trade(parent: VBoxContainer) -> void:
	var world = modal.get("world")
	if world == null:
		return
	var buyer = world.call("get_selected_actor")
	if buyer == null:
		_label(parent, "没有可交易的买家", 14, Color.RED)
		return

	_label(parent, "老铁杂货铺", 16, Color.CYAN)
	_label(parent, "废料: " + str(world.call("get_wallet")), 14, Color.ORANGE)

	var stock: Array = world.call("get_shop_stock")
	if stock.size() == 0:
		_label(parent, "商店已空", 12, Color(0.6, 0.6, 0.6))
		return

	var filter: String = modal.get("trade_filter")
	var filters := ["all", "part", "weapon", "consumable"]
	var filter_box := HBoxContainer.new()
	parent.add_child(filter_box)
	for f in filters:
		var btn_kind := "accent" if f == filter else "flat"
		_btn(filter_box, f, "filter_" + f, "set_trade_filter", {"filter": f}, btn_kind, 30)

	var buyer_uid: String = str(buyer.get("persistent_id"))
	for item in stock:
		var kind: String = str(item.get("kind"))
		if filter != "all" and kind != filter:
			continue
		var uid: String = str(item.get("uid"))
		var name: String = str(item.get("name"))
		var price: int = int(item.get("price"))
		var row := HBoxContainer.new()
		parent.add_child(row)
		_label(row, name, 12, Color.WHITE)
		_label(row, str(price) + " 废料", 12, Color.ORANGE)
		_btn(row, "买", "buy_" + uid, "buy_item", {"uid": uid, "buyer_id": buyer_uid}, "accent", 28)

	var inv: Node = buyer.get("inventory")
	if inv != null:
		_label(parent, "你的物品（点击出售）", 14, Color.CYAN)
		var items: Array = inv.call("get_all_items")
		for item in items:
			var uid: String = str(item.get("uid"))
			var name: String = str(item.get("name"))
			var kind: String = str(item.get("kind"))
			if kind == "quest":
				continue
			var sell_price: int = int(item.get("sell_price", 0))
			if sell_price <= 0:
				sell_price = 5
			var row := HBoxContainer.new()
			parent.add_child(row)
			_label(row, name, 12, Color.WHITE)
			_label(row, "+" + str(sell_price) + " 废料", 12, Color.GREEN)
			_btn(row, "卖", "sell_" + uid, "sell_item", {"uid": uid, "buyer_id": buyer_uid}, "normal", 28)

func _build_doctor(parent: VBoxContainer) -> void:
	var world = modal.get("world")
	if world == null:
		return
	var patient = world.call("get_selected_actor")
	if patient == null:
		_label(parent, "没有可治疗的角色", 14, Color.RED)
		return

	_label(parent, "诊所 · " + str(patient.get("display_name")), 16, Color.CYAN)
	var free: bool = bool(world.call("is_first_clinic_visit"))
	_label(parent, "费用: " + ("免费（首次）" if free else "30 废料"), 14, Color.ORANGE)

	_btn(parent, "全身治疗", "clinic_body", "clinic", {"mode": "body", "patient_id": str(patient.get("persistent_id"))}, "accent", 40)
	_btn(parent, "芯核维护", "clinic_core", "clinic", {"mode": "core", "patient_id": str(patient.get("persistent_id"))}, "normal", 40)

	var inv: Node = patient.get("inventory")
	if inv != null:
		var has_case: bool = bool(inv.call("has_item_id", "surgical_case"))
		var done: bool = bool(world.get("quest").call("is_side_done", "medic_box"))
		if has_case and not done:
			_btn(parent, "交付手术箱", "deliver_medic", "deliver_medic", {}, "accent", 36)
		elif done:
			_label(parent, "✓ 手术箱已交付", 12, Color.GREEN)

func _build_recruit(parent: VBoxContainer) -> void:
	var world = modal.get("world")
	if world == null:
		return
	var npc_id: String = modal.get("recruit_npc_id")
	var npc = world.call("find_actor_by_id", npc_id)
	if npc == null:
		_label(parent, "找不到该角色", 14, Color.RED)
		return

	_label(parent, str(npc.get("display_name")), 18, Color.CYAN)
	_label(parent, "Lv." + str(npc.get("stats").get("level")), 14, Color.WHITE)
	var cost: int = 0
	if npc_id == "recruit_anvil":
		cost = 40
	_label(parent, "招募费用: " + (str(cost) + " 废料" if cost > 0 else "免费"), 14, Color.ORANGE)
	_btn(parent, "确认招募", "confirm_recruit", "recruit", {"npc_id": npc_id}, "accent", 44)

func _build_loot(parent: VBoxContainer) -> void:
	var world = modal.get("world")
	if world == null:
		return
	var loot_id: String = modal.get("loot_id")
	var loot: Dictionary = world.call("find_loot", loot_id)
	if loot.is_empty():
		_label(parent, "战利品已消失", 14, Color.RED)
		return

	_label(parent, str(loot.get("label", "战利品")), 16, Color.CYAN)
	var scrap: int = int(loot.get("scrap", 0))
	if scrap > 0:
		_label(parent, "废料: " + str(scrap), 14, Color.ORANGE)

	var taker = world.call("get_selected_actor")
	if taker == null:
		_label(parent, "没有可拾取的角色", 14, Color.RED)
		return
	var taker_uid: String = str(taker.get("persistent_id"))

	var items: Array = loot.get("items", [])
	for item in items:
		var uid: String = str(item.get("uid"))
		var name: String = str(item.get("name"))
		var row := HBoxContainer.new()
		parent.add_child(row)
		_label(row, name, 12, Color.WHITE)
		_btn(row, "拿取", "loot_item_" + uid, "loot_take", {"loot_id": loot_id, "uid": uid, "unit_id": taker_uid}, "accent", 28)

	if items.size() > 0 or scrap > 0:
		_btn(parent, "拿取全部", "loot_all", "loot_take_all", {"loot_id": loot_id, "unit_id": taker_uid}, "orange", 40)

func _build_stash(parent: VBoxContainer) -> void:
	var world = modal.get("world")
	if world == null:
		return
	var unit = world.call("get_selected_actor")
	if unit == null:
		_label(parent, "没有可操作的角色", 14, Color.RED)
		return

	_label(parent, "共享仓库", 16, Color.CYAN)
	var stash = world.call("_stash_obj")
	if stash == null:
		_label(parent, "仓库未初始化", 14, Color.RED)
		return

	var stash_items: Array = stash.call("get_all_items")
	_label(parent, "仓库物品: " + str(stash_items.size()), 13, Color.WHITE)
	var unit_uid: String = str(unit.get("persistent_id"))
	for item in stash_items:
		var uid: String = str(item.get("uid"))
		var name: String = str(item.get("name"))
		var row := HBoxContainer.new()
		parent.add_child(row)
		_label(row, name, 12, Color.WHITE)
		_btn(row, "取出", "stash_take_" + uid, "stash", {"uid": uid, "to_stash": false, "unit_id": unit_uid}, "accent", 28)

	var inv: Node = unit.get("inventory")
	if inv != null:
		_label(parent, "你的背包", 14, Color.CYAN)
		var items: Array = inv.call("get_all_items")
		for item in items:
			var uid: String = str(item.get("uid"))
			var name: String = str(item.get("name"))
			var kind: String = str(item.get("kind"))
			if kind == "quest":
				continue
			var row := HBoxContainer.new()
			parent.add_child(row)
			_label(row, name, 12, Color.WHITE)
			_btn(row, "存入", "stash_put_" + uid, "stash", {"uid": uid, "to_stash": true, "unit_id": unit_uid}, "normal", 28)

func _build_map(parent: VBoxContainer) -> void:
	var world = modal.get("world")
	if world == null:
		return

	_label(parent, "荒原地图", 16, Color.CYAN)
	var MinimapScript = load("res://scripts/ui/minimap_view.gd")
	var minimap = MinimapScript.new()
	minimap.custom_minimum_size = Vector2(600, 400)
	minimap.set("world", world)
	minimap.set("large_mode", true)
	parent.add_child(minimap)

	_label(parent, "信标快行", 14, Color.CYAN)
	var unlocked: bool = bool(world.get("quest").world_flags.get("beacons_unlocked", false))
	if not unlocked:
		_label(parent, "修复信号终端后解锁", 12, Color(0.6, 0.6, 0.6))
		return

	var active: Dictionary = world.get("quest").world_flags.get("beacons_active", {})
	var beacons := ["base", "wastes", "camp", "hospital"]
	var names := {"base": "缝补站", "wastes": "废料旷野", "camp": "赤锈营地", "hospital": "装配医院"}
	var cd: float = float(world.get("fast_travel_cd"))
	if cd > 0.0:
		_label(parent, "冷却中: " + str(int(cd)) + "秒", 12, Color.ORANGE)
	for b in beacons:
		var is_active: bool = bool(active.get(b, false))
		var label: String = names.get(b, b) + (" ✓" if is_active else " ○")
		var btn := _btn(parent, label, "beacon_" + b, "fast_travel", {"beacon_id": b}, "accent" if is_active else "flat", 32)
		btn.disabled = not is_active
