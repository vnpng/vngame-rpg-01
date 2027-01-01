extends RefCounted

const U = preload("res://scripts/ui/ui_theme.gd")
const BodyDiagramScript = preload("res://scripts/ui/body_diagram.gd")
const MinimapScript = preload("res://scripts/ui/minimap_view.gd")
const MedicalScript = preload("res://scripts/core/medical_service.gd")
const GameDataScript = preload("res://scripts/core/game_data.gd")

var modal: Node = null

func build(kind: String) -> void:
	match kind:
		"assembly":
			_build_assembly()
		"trade":
			_build_trade()
		"doctor":
			_build_doctor()
		"recruit":
			_build_recruit()
		"loot":
			_build_loot()
		"stash":
			_build_stash()
		"map":
			_build_map()

func _box() -> VBoxContainer:
	return modal.get("_body_box") as VBoxContainer

func _vbox(parent: Node, sep: int = 6) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", sep)
	parent.add_child(v)
	return v

func _label(parent: Node, text: String, size_px: int = 13, col: Color = U.TEXT) -> Label:
	var l := U.make_label(text, size_px, col)
	parent.add_child(l)
	return l

func _btn(parent: Node, text: String, name_s: String, action: String, payload: Dictionary = {}, kind: String = "normal", h: float = 32.0) -> Button:
	var b := U.make_button(text, name_s, h, kind)
	b.custom_minimum_size.x = 0
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	b.pressed.connect(Callable(modal, "emit_action").bind(action, payload.duplicate(true)))
	parent.add_child(b)
	return b

func _slot_cn(s: String) -> String:
	return str(GameDataScript.SLOT_NAMES.get(s, s))

func _find_unit(id: String) -> Variant:
	if world == null or id == "":
		return null
	return world.call("find_actor_by_id", id)

var world: Node2D:
	get:
		return modal.get("world") as Node2D

func _scroll_area(parent: Node, min_h: float) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, min_h)
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(sc)
	return _vbox(sc, 5)

func _asm_operator() -> Variant:
	if world == null:
		return null
	return _find_unit(str(modal.call("asm_operator_id")))

func _asm_target() -> Variant:
	var t: Variant = _find_unit(str(modal.get("asm_unit_id")))
	if t == null:
		return _asm_operator()
	return t

func _build_assembly() -> void:
	var root_box := _box()
	var op: Variant = _asm_operator()
	var target: Variant = _asm_target()
	var near := false
	var dist_m := 0
	if op != null and world != null:
		near = bool(world.call("is_near_assembly_bench", op.get("position"))) or (target != null and bool(world.call("is_near_assembly_bench", target.get("position"))))
		var bench: Dictionary = world.call("nearest_assembly_bench", op.get("position"))
		if not bench.is_empty():
			dist_m = int((op.get("position") as Vector2).distance_to(bench["pos"]) / 32.0)

	var banner := U.make_card(U.CYAN if near else U.WARN, 8)
	root_box.add_child(banner)
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 12)
	banner.add_child(bh)
	var btxt := U.make_label(("● 装配台信号正常：可执行替换与原位修复" if near else "○ 当前不在装配台旁：可预览身体与部件，靠近后才能安装") + "（最近装配台约 %d 米）" % dist_m, 13, U.GOOD if near else U.WARN)
	btxt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bh.add_child(btxt)
	var go_b := _btn(bh, "自动前往最近装配台", "BtnGoToBench", "navigate_bench", {}, "accent", 32)
	go_b.size_flags_horizontal = Control.SIZE_SHRINK_END
	go_b.custom_minimum_size.x = 190

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 12)
	root_box.add_child(cols)

	var left_card := U.make_card(U.BORDER, 8)
	left_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_card.size_flags_stretch_ratio = 0.95
	cols.add_child(left_card)
	var lv := _vbox(left_card, 6)
	lv.add_child(U.make_label("1. 选择角色与槽位", 14, U.ORANGE, false))
	var unit_opt := OptionButton.new()
	unit_opt.name = "AsmUnitSelect"
	unit_opt.custom_minimum_size.y = 34
	var candidates: Array = []
	if world != null:
		for u in world.call("active_party_units"):
			if not u.call("is_dead"):
				candidates.append(u)
		if candidates.is_empty() and target != null:
			candidates.append(target)
	var ids: Array = []
	var sel_idx := 0
	for i in range(candidates.size()):
		var u = candidates[i]
		ids.append(str(u.get("persistent_id")))
		unit_opt.add_item(str(u.get("display_name")) + ("（当前目标）" if str(u.get("persistent_id")) == str(modal.get("asm_unit_id")) else ""))
		if str(u.get("persistent_id")) == str(modal.get("asm_unit_id")):
			sel_idx = i
	unit_opt.selected = sel_idx
	unit_opt.set_meta("ids", ids)
	unit_opt.item_selected.connect(func(idx):
		var arr: Array = unit_opt.get_meta("ids", [])
		if idx >= 0 and idx < arr.size():
			modal.set("asm_unit_id", arr[idx])
			modal.call("_rebuild_body")
	)
	lv.add_child(unit_opt)

	if target != null:
		var d := BodyDiagramScript.new()
		d.custom_minimum_size = Vector2(190, 178)
		d.select_slot(str(modal.get("asm_slot")))
		d.set_body(target.body)
		d.connect("slot_selected", Callable(modal, "select_asm_slot"))
		lv.add_child(d)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	lv.add_child(grid)
	for slot in GameDataScript.SLOTS:
		var inf: Dictionary = target.body.slot_info(slot) if target != null else {}
		var txt := "%s %s" % [_slot_cn(slot), ("缺失" if bool(inf.get("empty", true)) else "%d/%d" % [int(inf.get("hp", 0)), int(inf.get("max_hp", 0))])]
		var sb := U.make_button(txt, "AsmSlot_" + slot, 30, "accent" if str(modal.get("asm_slot")) == slot else "flat")
		sb.custom_minimum_size.x = 0
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.clip_text = true
		sb.add_theme_font_size_override("font_size", 12)
		sb.pressed.connect(Callable(modal, "select_asm_slot").bind(slot))
		grid.add_child(sb)

	var mid_card := U.make_card(U.BORDER, 8)
	mid_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_card.size_flags_stretch_ratio = 0.95
	cols.add_child(mid_card)
	var mv := _vbox(mid_card, 6)
	mv.add_child(U.make_label("2. 当前部件与台修", 14, U.ORANGE, false))
	mv.add_child(U.make_label("槽位：" + _slot_cn(str(modal.get("asm_slot"))), 16, U.CYAN, false))
	if target != null:
		var cur: Dictionary = target.body.slot_info(str(modal.get("asm_slot")))
		if bool(cur.get("empty", true)):
			mv.add_child(U.make_label("当前槽位为空（肢体已断落）。\n请直接从右侧选择对应部件安装。", 13, U.WARN))
		else:
			var state_s := "已损毁（耐久 0）" if bool(cur["destroyed"]) else ("出血 %.1f" % float(cur["bleed"]) if float(cur["bleed"]) > 0.2 else "可正常工作")
			mv.add_child(U.make_label("%s（T%d）\n耐久：%d / %d\n护甲：%.0f  |  材质：%s\n重量：%.1f kg  |  状态：%s" % [
				str(cur.get("name")), int(cur.get("tier", 1)), int(cur["hp"]), int(cur["max_hp"]), float(cur["armor"]), U.material_label(str(cur["material"])), float(cur["weight"]), state_s
			], 12, U.TEXT))
			var mt := U.mods_text(cur.get("mods", {}))
			if mt != "":
				mv.add_child(U.make_label("加成：" + mt, 11, U.CYAN))
		mv.add_child(U.make_label("修理不换装，优先用背包对应耗材，缺耗材时按废料折价支付（需在台旁）。", 11, U.TEXT_DIM))
		var rb1 := _btn(mv, "台修当前部件（部分恢复）", "BtnBenchRepair", "bench_repair", {"operator_id": modal.call("asm_operator_id"), "target_unit_id": str(modal.get("asm_unit_id")), "slot": str(modal.get("asm_slot")), "full": false}, "normal", 32)
		var rb2 := _btn(mv, "台修当前部件（完全修满）", "BtnBenchRepairFull", "bench_repair", {"operator_id": modal.call("asm_operator_id"), "target_unit_id": str(modal.get("asm_unit_id")), "slot": str(modal.get("asm_slot")), "full": true}, "accent", 32)
		rb1.disabled = target.body.is_empty(str(modal.get("asm_slot"))) or target.call("is_dead") or not near
		rb2.disabled = rb1.disabled
		if target.body.is_downed() and str(modal.get("asm_slot")) != "torso":
			mv.add_child(U.make_label("警告：该角色躯干损毁正处于倒地状态！修复或替换躯干才能恢复行动。", 12, U.BAD))
		elif target.call("is_dead"):
			mv.add_child(U.make_label("该角色芯核已熄灭，装配台无法复活死者。", 12, U.BAD))

	var right_card := U.make_card(U.CYAN if near else U.BORDER, 8)
	right_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_card.size_flags_stretch_ratio = 1.35
	cols.add_child(right_card)
	var rv := _vbox(right_card, 6)
	var op_name := str(op.get("display_name")) if op != null else "角色"
	rv.add_child(U.make_label("3. 选择新部件（用 %s 的背包）" % op_name, 14, U.ORANGE, false))

	var cand_list: Array = op.inventory.call("part_entries_for_slot", str(modal.get("asm_slot"))) if op != null else []
	if cand_list.is_empty():
		rv.add_child(U.make_label("背包里暂时没有“%s”槽位的部件。\n去商人老铁处购买、搜刮箱子，或搜刮敌人遗体上的可用部件。" % _slot_cn(str(modal.get("asm_slot"))), 12, U.TEXT_DIM))

	for e in cand_list:
		var pid := str(e["id"])
		var pdef := GameDataScript.part_def(pid)
		var uid := str(e["uid"])
		var is_sel := str(modal.get("asm_selected_uid")) == uid
		var row_txt := "%s   %d/%d 耐久" % [str(pdef.get("name", pid)), int(e["hp"]), int(e["max_hp"])]
		var pb := U.make_button(row_txt, "AsmPart_" + uid, 30, "accent" if is_sel else "flat")
		pb.custom_minimum_size.x = 0
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.clip_text = true
		pb.pressed.connect(Callable(self, "_pick_asm_part").bind(uid))
		rv.add_child(pb)

	rv.add_child(U.make_label("部件属性与替换对比", 12, U.CYAN, false))
	var chosen: Dictionary = op.inventory.find_entry(str(modal.get("asm_selected_uid"))) if op != null else {}
	if chosen.is_empty() == false:
		var pdef2 := GameDataScript.part_def(str(chosen["id"]))
		rv.add_child(U.make_label("%s · T%d · %s\n当前耐久 %d / %d（装上就是这个耐久）\n护甲 %.0f · 重量 %.1fkg" % [
			str(pdef2.get("name")), int(pdef2.get("tier", 1)), U.material_label(str(pdef2.get("material", "flesh"))), int(chosen["hp"]), int(chosen["max_hp"]), float(pdef2.get("armor", 0)), float(pdef2.get("weight", 0))
		], 12, U.TEXT))
		var mt2 := U.mods_text(pdef2.get("mods", {}))
		if mt2 != "":
			rv.add_child(U.make_label("属性：" + mt2, 11, U.CYAN))
		if target != null and target.body.has_part(str(modal.get("asm_slot"))):
			var old_i: Variant = target.body.slot_info(str(modal.get("asm_slot")))
			rv.add_child(U.make_label("对比当前：最大耐久 %+.0f，护甲 %+.0f" % [float(pdef2.get("max_hp", 0)) - float(old_i.get("max_hp", 0)), float(pdef2.get("armor", 0)) - float(old_i.get("armor", 0))], 11, U.WARN))
		var tier := int(pdef2.get("tier", 1))
		var eng := int(op.stats.get("attrs").get("engineering", 5)) if op != null else 5
		rv.add_child(U.make_label("本次装配工时费：%d 废料（当前持有 %d）" % [MedicalScript.assembly_fee(tier, eng), world.call("get_wallet") if world != null else 0], 12, U.ORANGE, false))
	else:
		rv.add_child(U.make_label("点击上方列表中的一件部件查看详情并安装。\n提示：部件若耐久不满，可先在背包“预修”再装。", 11, U.TEXT_DIM))

	if str(modal.get("asm_slot")) == "core":
		rv.add_child(U.make_label("芯核警告：安装芯核会将意识迁移到新核心，首次点击后会弹出二次确认。已死亡角色不能通过换芯复活。", 11, U.BAD))

	var confirm := _btn(rv, "安装所选部件到" + _slot_cn(str(modal.get("asm_slot"))), "AssembleConfirm", "assemble", {
		"operator_id": modal.call("asm_operator_id"),
		"target_unit_id": str(modal.get("asm_unit_id")),
		"slot": str(modal.get("asm_slot")),
		"uid": str(modal.get("asm_selected_uid")),
		"confirm_core": false,
	}, "orange", 42)
	confirm.disabled = (str(modal.get("asm_selected_uid")) == "" or not near or target == null or target.call("is_dead"))

func _pick_asm_part(uid: String) -> void:
	modal.set("asm_selected_uid", uid)
	modal.call("_rebuild_body")

func _build_trade() -> void:
	var root_box := _box()
	if world == null:
		return
	var buyer: Variant = _trade_buyer()
	if buyer == null:
		root_box.add_child(U.make_label("没有可交易的存活角色。", 14, U.BAD))
		return
	var head_card := U.make_card(U.ORANGE, 8)
	root_box.add_child(head_card)
	var hh := HBoxContainer.new()
	hh.add_theme_constant_override("separation", 12)
	head_card.add_child(hh)
	hh.add_child(U.make_label("交易角色：%s  |  共享废料：%d" % [str(buyer.get("display_name")), int(world.call("get_wallet"))], 15, U.ORANGE, false))
	var disc_txt := "已享商路折扣：买价 85 折、卖价 58%" if bool(world.get("quest").world_flags.get("merchant_discount", false)) else "基础价：原价购买、50% 回收（完成赤锈商路悬赏可得折扣）"
	hh.add_child(U.make_label(disc_txt, 12, U.TEXT_DIM))

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 12)
	root_box.add_child(cols)

	var scard := U.make_card(U.BORDER, 8)
	scard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scard.size_flags_stretch_ratio = 1.2
	cols.add_child(scard)
	var sv := _vbox(scard, 5)
	sv.add_child(U.make_label("商店货架（左侧买，右侧卖自己的东西）", 13, U.CYAN))
	var fh := HBoxContainer.new()
	fh.add_theme_constant_override("separation", 4)
	sv.add_child(fh)
	for f_it in [["all", "全部"], ["part", "部件"], ["weapon", "武器"], ["consumable", "耗材"]]:
		var fb := U.make_button(str(f_it[1]), "ShopFilter_" + str(f_it[0]), 28, "accent" if str(modal.get("trade_filter")) == str(f_it[0]) else "flat")
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb.custom_minimum_size.x = 0
		fb.pressed.connect(func():
			modal.set("trade_filter", f_it[0])
			modal.call("_rebuild_body")
		)
		fh.add_child(fb)

	var shop_box := _scroll_area(sv, 435)
	for st in world.call("get_shop_stock"):
		var id := str(st["id"])
		var kind := GameDataScript.item_kind(id)
		var tf := str(modal.get("trade_filter"))
		if tf != "all" and kind != tf:
			continue
		var unit_price := int(world.call("_compute_shop_buy_unit", id, float(st.get("hp", 0)), float(st.get("max_hp", 0))))
		var card := U.make_card(U.BORDER, 6)
		shop_box.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		card.add_child(row)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var suffix := " ×%d" % int(st["count"]) if int(st.get("count", 1)) > 1 else ""
		if kind == "part":
			suffix = " 耐久%d/%d" % [int(st["hp"]), int(st["max_hp"])]
		info.add_child(U.make_label(GameDataScript.item_name(id) + suffix, 12, U.TEXT, false))
		info.add_child(U.make_label("单价 %d 废料" % unit_price, 11, U.TEXT_DIM, false))
		var b1 := _btn(row, "买1", "Buy_" + str(st["uid"]), "buy_item", {"uid": st["uid"], "qty": 1, "unit_id": buyer.get("persistent_id")}, "accent", 30)
		b1.custom_minimum_size.x = 48
		if kind == "consumable":
			var b5 := _btn(row, "买5", "Buy5_" + str(st["uid"]), "buy_item", {"uid": st["uid"], "qty": 5, "unit_id": buyer.get("persistent_id")}, "normal", 30)
			b5.custom_minimum_size.x = 50

	var pcard := U.make_card(U.BORDER, 8)
	pcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pcard.size_flags_stretch_ratio = 1.0
	cols.add_child(pcard)
	var pv := _vbox(pcard, 5)
	pv.add_child(U.make_label("你的背包（点击出售，部件按剩余耐久折价）", 13, U.CYAN))
	var bag_box := _scroll_area(pv, 435)
	var entries: Array = buyer.inventory.get_entries()
	for e in entries:
		var id := str(e["id"])
		if GameDataScript.item_kind(id) == "quest":
			continue
		var hp_mult := 1.0
		if GameDataScript.item_kind(id) == "part" and float(e.get("max_hp", 0)) > 0.0:
			hp_mult = 0.3 + 0.7 * float(e["hp"]) / float(e["max_hp"])
		var sell_est := maxi(1, int(round(float(GameDataScript.item_value(id)) * (0.58 if bool(world.get("quest").world_flags.get("merchant_discount", false)) else 0.5) * hp_mult)))
		var card := U.make_card(U.BORDER, 6)
		bag_box.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		card.add_child(row)
		var txt := GameDataScript.item_name(id)
		if int(e.get("count", 1)) > 1:
			txt += " ×%d" % int(e["count"])
		elif GameDataScript.item_kind(id) == "part":
			txt += " (%d)" % int(e["hp"])
		var l := U.make_label(txt + " · 约%d废料" % sell_est, 11, U.TEXT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var sb := _btn(row, "出售1", "Sell_" + str(e["uid"]), "sell_item", {"uid": e["uid"], "unit_id": buyer.get("persistent_id")}, "normal", 30)
		sb.custom_minimum_size.x = 62

func _trade_buyer() -> Variant:
	if world == null:
		return null
	var bid := str(modal.get("trade_buyer_id"))
	if bid != "":
		var u: Variant = _find_unit(bid)
		if u != null and not u.call("is_dead"):
			return u
	return world.call("get_selected_actor")

func _build_doctor() -> void:
	var root_box := _box()
	if world == null:
		return
	var free_avail := not bool(world.get("quest").world_flags.get("free_clinic_used", false))
	var discounted := bool(world.get("quest").world_flags.get("doctor_discount", false))
	root_box.add_child(U.make_label("白芷：“只要芯核还亮着，剩下的我都能给你缝起来。”", 16, U.CYAN))
	var card := U.make_card(U.GOOD if free_avail else U.BORDER, 10)
	root_box.add_child(card)
	var cv := _vbox(card, 8)
	cv.add_child(U.make_label("诊所服务（作用于当前全部外出队员）", 15, U.ORANGE, false))
	var body_cost := 0 if free_avail else (15 if discounted else 25)
	cv.add_child(U.make_label("• 全身清创与躯体修复：修复非核心部件与倒地躯干、清理出血。费用：%s" % ("0 废料（首次免费检查）" if free_avail else "%d 废料" % body_cost), 13, U.TEXT))
	cv.add_child(U.make_label("• 芯核深度维护：恢复所有存活外出队员的芯核耐久至满（不能复活已死角色）。费用：30 废料" + ("（首次免费检查也可抵一次）" if free_avail else ""), 13, U.TEXT))
	cv.add_child(U.make_label("当前共享废料：%d" % int(world.call("get_wallet")), 12, U.ORANGE, false))
	_btn(cv, "接受全身清创治疗", "BtnClinicBody", "clinic", {"mode": "body"}, "accent", 38)
	_btn(cv, "接受芯核深度维护", "BtnClinicCore", "clinic", {"mode": "core"}, "normal", 38)

	_label(root_box, "外出队员当前身体状况", 14, U.CYAN)
	for u in world.call("active_party_units"):
		var parts_s: Array[String] = []
		for s in ["torso", "left_arm", "right_arm", "left_leg", "right_leg", "head", "core"]:
			var inf: Dictionary = u.body.slot_info(s)
			if bool(inf["destroyed"]) or float(inf["bleed"]) >= 1.0 or float(inf["ratio"]) < 0.8:
				parts_s.append("%s%d" % [_slot_cn(s).substr(0, 1), int(inf["hp"])])
		_label(root_box, "%s：%s" % [str(u.get("display_name")), "状态良好" if parts_s.is_empty() else "需关注 " + "，".join(parts_s)], 12, U.TEXT_DIM)

	var scard := U.make_card(U.ORANGE.darkened(0.3), 8)
	root_box.add_child(scard)
	var sv := _vbox(scard, 6)
	sv.add_child(U.make_label("支线：医生的手术箱 — " + str(world.get("quest").call("side_progress_text", "medic_box")), 12, U.TEXT))
	var has_case := int(world.call("party_item_count", "surgical_case")) > 0
	var deliver := _btn(sv, "归还手术箱（奖励凝胶×3、维修包×2、永久治疗折扣）", "BtnDeliverMedic", "deliver_medic", {}, "orange", 34)
	deliver.disabled = bool(world.get("quest").call("is_side_done", "medic_box")) or not has_case

func _build_recruit() -> void:
	var root_box := _box()
	if world == null:
		return
	var npc: Variant = _find_unit(str(modal.get("recruit_npc_id")))
	if npc == null:
		root_box.add_child(U.make_label("目标已离开。", 14, U.BAD))
		return
	root_box.add_child(U.make_label(str(npc.get("display_name")) + " · " + str(npc.get("faction_label")), 18, U.ORANGE))
	var w: Variant = npc.current_weapon()
	root_box.add_child(U.make_label("等级 Lv.%d  |  擅长武器：%s\n四维：力量%d 敏捷%d 感知%d 工程%d" % [int(npc.stats.get("level")), str(w.get("name")), int(npc.stats.get("attrs").get("strength", 5)), int(npc.stats.get("attrs").get("agility", 5)), int(npc.stats.get("attrs").get("perception", 5)), int(npc.stats.get("attrs").get("engineering", 5))], 13, U.TEXT))
	var slot_desc: Array[String] = []
	for s in GameDataScript.SLOTS:
		var inf: Dictionary = npc.body.slot_info(s)
		slot_desc.append("%s(%d)" % [_slot_cn(s), int(inf.get("hp", 0))])
	root_box.add_child(U.make_label("当前身体部件与耐久：\n" + "  ".join(slot_desc), 12, U.TEXT_DIM))

	var cost := int(GameDataScript.archetype(str(npc.get("archetype_id"))).get("recruit_cost", 0))
	if bool(world.get("quest").world_flags.get("anvil_free", false)) or bool(world.get("quest").call("is_side_done", "camp_bounty")):
		cost = 0
	root_box.add_child(U.make_label("招募费用：%s\n若外出小队未满 3 人将立即同行；若已满则进入缝补站后备名单，可随时在“队伍”页换入换出。" % ("免费（信赖你 / 老铁作保）" if cost == 0 else "%d 废料（当前持有 %d）" % [cost, int(world.call("get_wallet"))]), 13, U.CYAN))
	_btn(root_box, "确认招募入伙", "BtnConfirmRecruit", "recruit", {"npc_id": str(npc.get("persistent_id"))}, "orange", 40)

func _build_loot() -> void:
	var root_box := _box()
	if world == null:
		return
	var bag: Dictionary = {}
	for l in world.get("ground_loot"):
		if str(l.get("id", "")) == str(modal.get("loot_id")):
			bag = l
			break
	if bag.is_empty():
		root_box.add_child(U.make_label("这堆战利品已经被拿空或消失了。", 14, U.TEXT_DIM))
		return
	var u: Variant = _asm_operator()
	root_box.add_child(U.make_label("%s  |  内含废料 %d  |  拾取至：%s 的背包" % [str(bag.get("label", "战利品")), int(bag.get("scrap", 0)), str(u.get("display_name")) if u != null else "角色"], 13, U.CYAN))
	_btn(root_box, "拿取全部物品与废料", "BtnLootAll", "loot_take_all", {"loot_id": bag["id"], "unit_id": modal.call("asm_operator_id")}, "orange", 38)
	var list_box := _scroll_area(root_box, 410)
	for e in bag.get("items", []):
		var id := str(e["id"])
		var card := U.make_card(U.BORDER, 6)
		list_box.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)
		var txt := GameDataScript.item_name(id)
		var detail := "数量 ×%d" % int(e.get("count", 1))
		if GameDataScript.item_kind(id) == "part":
			detail = "耐久 %d/%d（可装可修） · 护甲 %.0f" % [int(e["hp"]), int(e["max_hp"]), float(GameDataScript.part_def(id).get("armor", 0))]
		elif GameDataScript.item_kind(id) == "weapon":
			detail = "武器 · 伤害 %.0f · 射程 %.0f" % [float(GameDataScript.weapon_def(id).get("damage", 0)), float(GameDataScript.weapon_def(id).get("range", 0))]
		var v := _vbox(row, 2)
		v.add_child(U.make_label(txt, 13, U.TEXT, false))
		v.add_child(U.make_label(detail, 11, U.TEXT_DIM, false))
		var b := _btn(row, "拿取", "LootItem_" + str(e["uid"]), "loot_take", {"loot_id": bag["id"], "uid": e["uid"], "unit_id": modal.call("asm_operator_id")}, "accent", 30)
		b.custom_minimum_size.x = 80

func _build_stash() -> void:
	var root_box := _box()
	if world == null:
		return
	var u: Variant = world.call("get_selected_actor")
	root_box.add_child(U.make_label("仓库不计负重、全队共用，存放在缝补站本机。角色背包超重时会减速，可回来存放备件。", 12, U.TEXT_DIM))
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 12)
	root_box.add_child(cols)

	var lcard := U.make_card(U.BORDER, 8)
	lcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(lcard)
	var lv := _vbox(lcard, 5)
	lv.add_child(U.make_label("角色背包 → 点击存入", 13, U.CYAN, false))
	var lbox := _scroll_area(lv, 440)
	if u != null:
		for e in u.inventory.get_entries():
			var id := str(e["id"])
			var row := HBoxContainer.new()
			lbox.add_child(row)
			var l := U.make_label(GameDataScript.item_name(id) + ((" ×%d" % int(e["count"])) if int(e["count"]) > 1 else ""), 12, U.TEXT)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(l)
			var b := _btn(row, "存入", "StashPut_" + str(e["uid"]), "stash", {"uid": e["uid"], "to_stash": true}, "flat", 28)
			b.custom_minimum_size.x = 56

	var rcard := U.make_card(U.BORDER, 8)
	rcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(rcard)
	var rv := _vbox(rcard, 5)
	rv.add_child(U.make_label("共享仓库 → 点击取出", 13, U.ORANGE, false))
	var rbox := _scroll_area(rv, 440)
	var stash = world.call("_stash_obj")
	for e in stash.get("entries"):
		var id := str(e["id"])
		var row := HBoxContainer.new()
		rbox.add_child(row)
		var l := U.make_label(GameDataScript.item_name(id) + ((" ×%d" % int(e["count"])) if int(e["count"]) > 1 else ""), 12, U.TEXT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var b := _btn(row, "取出", "StashTake_" + str(e["uid"]), "stash", {"uid": e["uid"], "to_stash": false}, "accent", 28)
		b.custom_minimum_size.x = 56

func _build_map() -> void:
	var root_box := _box()
	if world == null:
		return
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 14)
	root_box.add_child(cols)
	var map_v := MinimapScript.new()
	map_v.large_mode = true
	map_v.world = world
	map_v.custom_minimum_size = Vector2(690, 520)
	map_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_v.connect("map_clicked", func(wp): modal.emit_action("map_move_to", {"pos": wp}))
	cols.add_child(map_v)

	var rv := _vbox(cols, 8)
	rv.custom_minimum_size.x = 280
	var q: Node = world.get("quest")
	var obj: Dictionary = q.call("current_objective")
	rv.add_child(U.make_label("当前主线目标", 13, U.ORANGE, false))
	rv.add_child(U.make_label(str(obj.get("title")), 14, U.TEXT))
	rv.add_child(U.make_label(str(obj.get("desc")), 12, U.TEXT_DIM))
	_btn(rv, "自动前往主线目标", "BtnMapNavQuest", "navigate_quest", {"close_modal": true}, "accent", 34)

	rv.add_child(U.make_label("信标快行（非战斗且已激活信标可用）", 13, U.ORANGE, false))
	var unlocked := bool(q.world_flags.get("beacons_unlocked", false))
	var cd := float(world.get("fast_travel_cd"))
	if not unlocked:
		rv.add_child(U.make_label("尚未解锁：先修复缝补站信号终端。", 11, U.WARN))
	elif cd > 0.0:
		rv.add_child(U.make_label("信标充能冷却中：约 %d 秒" % int(ceil(cd)), 11, U.TEXT_DIM))
	else:
		rv.add_child(U.make_label("信标网络在线。靠近新信标 320 像素内即可自动激活。", 11, U.TEXT_DIM))

	for b_info in [["base", "缝补站信标"], ["wastes", "废料旷野信标"], ["camp", "赤锈营地信标"], ["hospital", "装配医院信标"]]:
		var bid := str(b_info[0])
		var active := bool(q.world_flags.get("beacons_active", {}).get(bid, false))
		var fb := _btn(rv, ("✓ " if active else "○ ") + str(b_info[1]), "FastTravel_" + bid, "fast_travel", {"beacon_id": bid}, "normal", 32)
		fb.disabled = not unlocked or not active

	rv.add_child(U.make_label("地图图例：\n● 青色 = 你的小队   ● 红色 = 敌人   ◆ 金菱 = 目标\n小方块 = 装配台   圆点 = 区域信标\n\n提示：安全区（缝补站）内敌人不会追入。荒野被打残时别硬拼，撤回台修再回来。", 11, U.TEXT_DIM))
