class_name GameHUD
extends Control

signal ui_command(action: String, payload: Dictionary)

const U = preload("res://scripts/ui/ui_theme.gd")
const BodyDiagramScript = preload("res://scripts/ui/body_diagram.gd")
const MinimapScript = preload("res://scripts/ui/minimap_view.gd")

var world: Node2D = null
var current_tab: String = "body"
var selected_slot: String = "left_arm"
var selected_bag_uid: String = ""
var bag_filter: String = "all"
var event_log: Array[String] = []

var _built: bool = false
var _top_bar: PanelContainer
var _right_panel: PanelContainer
var _squad_bar: PanelContainer
var _hotbar: PanelContainer
var _minimap_box: PanelContainer
var _minimap: MinimapView
var _content_box: VBoxContainer
var _unit_header: Label
var _zone_label: Label
var _clock_label: Label
var _scrap_label: Label
var _boss_box: PanelContainer
var _boss_title: Label
var _boss_bar: ProgressBar
var _boss_core_bar: ProgressBar
var _boss_sub: Label
var _toast_box: VBoxContainer

var _squad_buttons: Array[Button] = []
var _slot_bar_refs: Dictionary = {}
var _toasts: Array = []
var _refresh_timer: float = 0.0
var _bound_world: Node2D = null

func _ready() -> void:
	theme = U.build_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not _built:
		_build_chrome()
	if world != null:
		bind_world(world)

func bind_world(w: Node2D) -> void:
	if _bound_world != null and is_instance_valid(_bound_world) and _bound_world.is_connected("toast_requested", Callable(self, "push_toast")):
		_bound_world.disconnect("toast_requested", Callable(self, "push_toast"))
	world = w
	_bound_world = w
	if not _built:
		_build_chrome()
	if _minimap != null:
		_minimap.world = w
	if w != null and w.has_signal("toast_requested"):
		w.connect("toast_requested", Callable(self, "push_toast"))
	_rebuild_content()

func push_toast(text: String, color: Color = U.TEXT) -> void:
	if text == "":
		return
	_toasts.append({"text": text, "color": color, "ttl": 5.0})
	if _toasts.size() > 3:
		_toasts.pop_front()
	event_log.push_front(text)
	if event_log.size() > 24:
		event_log.resize(24)
	_render_toasts()

func _anchor(c: Control, al: float, at: float, ar: float, ab: float, ol: float, ot: float, or_: float, ob: float) -> void:
	c.anchor_left = al
	c.anchor_top = at
	c.anchor_right = ar
	c.anchor_bottom = ab
	c.offset_left = ol
	c.offset_top = ot
	c.offset_right = or_
	c.offset_bottom = ob

func _emit(action: String, payload: Dictionary = {}) -> void:
	match action:
		"select_tab":
			select_tab(str(payload.get("tab", "body")))
			return
		"select_slot_local":
			selected_slot = str(payload.get("slot", selected_slot))
			_rebuild_content()
			return
		"filter_bag":
			bag_filter = str(payload.get("filter", "all"))
			_rebuild_content()
			return
		"select_bag_item":
			selected_bag_uid = str(payload.get("uid", ""))
			_rebuild_content()
			return
	emit_signal("ui_command", action, payload.duplicate(true))

func _btn(text: String, node_name: String, action: String, payload: Dictionary = {}, kind: String = "normal", min_h: float = 30.0, min_w: float = 0.0) -> Button:
	var b := U.make_button(text, node_name, min_h, kind)
	if min_w > 0.0:
		b.custom_minimum_size.x = min_w
	b.clip_text = true
	b.pressed.connect(Callable(self, "_emit").bind(action, payload.duplicate(true)))
	return b

func _build_chrome() -> void:
	if _built:
		return
	_built = true
	theme = U.build_theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Top bar.
	_top_bar = PanelContainer.new()
	_top_bar.name = "TopBar"
	_top_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_anchor(_top_bar, 0, 0, 1, 0, 8, 8, -8, 58)
	add_child(_top_bar)
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 5)
	_top_bar.add_child(th)
	_zone_label = U.make_label("缝补站", 14, U.CYAN, false)
	_zone_label.custom_minimum_size.x = 96
	th.add_child(_zone_label)
	_clock_label = U.make_label("08:30", 12, U.TEXT_DIM, false)
	_clock_label.custom_minimum_size.x = 64
	th.add_child(_clock_label)
	_scrap_label = U.make_label("废料 55", 14, U.ORANGE, false)
	_scrap_label.custom_minimum_size.x = 76
	th.add_child(_scrap_label)
	th.add_child(_btn("互动", "BtnInteract", "interact", {}, "normal", 32, 46))
	th.add_child(_btn("装配", "BtnAssembly", "open_assembly", {}, "accent", 32, 46))
	th.add_child(_btn("急救", "BtnHotTopHeal", "quick_heal", {}, "normal", 32, 46))
	th.add_child(_btn("地图", "BtnMap", "open_map", {}, "normal", 32, 46))
	th.add_child(_btn("帮助", "BtnHelp", "open_help", {}, "normal", 32, 46))
	th.add_child(_btn("存档", "BtnSave", "open_saves", {}, "normal", 32, 46))
	th.add_child(_btn("菜单", "BtnMenu", "open_pause", {}, "normal", 32, 46))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	th.add_child(spacer)
	th.add_child(_btn("❚❚", "BtnPause", "toggle_pause", {}, "orange", 32, 38))
	th.add_child(_btn("1x", "BtnSpeed1", "set_speed", {"index": 1}, "normal", 32, 36))
	th.add_child(_btn("2x", "BtnSpeed2", "set_speed", {"index": 2}, "normal", 32, 36))
	th.add_child(_btn("3x", "BtnSpeed3", "set_speed", {"index": 3}, "normal", 32, 36))

	# Minimap panel.
	_minimap_box = PanelContainer.new()
	_minimap_box.name = "MinimapBox"
	_anchor(_minimap_box, 0, 0, 0, 0, 8, 64, 214, 216)
	_minimap_box.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_minimap_box)
	_minimap = MinimapScript.new()
	_minimap.name = "MinimapCanvas"
	_minimap.custom_minimum_size = Vector2(180, 132)
	_minimap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_minimap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_minimap.connect("map_clicked", Callable(self, "_on_minimap_clicked"))
	_minimap_box.add_child(_minimap)

	# Right inspector panel.
	_right_panel = PanelContainer.new()
	_right_panel.name = "RightPanel"
	_right_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_anchor(_right_panel, 1, 0, 1, 1, -356, 64, -8, -80)
	add_child(_right_panel)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	_right_panel.add_child(rv)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	rv.add_child(tabs)
	for item in [["body", "部位", "TabBody"], ["bag", "背包", "TabBag"], ["quest", "任务", "TabQuest"], ["party", "队伍", "TabParty"]]:
		var tb := _btn(str(item[1]), str(item[2]), "select_tab", {"tab": item[0]}, "normal", 32)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size.x = 0
		tabs.add_child(tb)
	_unit_header = U.make_label("", 13, U.CYAN, true)
	_unit_header.name = "UnitHeaderLabel"
	rv.add_child(_unit_header)
	var scroll := ScrollContainer.new()
	scroll.name = "ContentScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rv.add_child(scroll)
	_content_box = VBoxContainer.new()
	_content_box.name = "ContentVBox"
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.add_theme_constant_override("separation", 5)
	scroll.add_child(_content_box)

	# Squad cards bottom-left.
	_squad_bar = PanelContainer.new()
	_squad_bar.name = "SquadBar"
	_squad_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_anchor(_squad_bar, 0, 1, 0, 1, 8, -72, 334, -8)
	add_child(_squad_bar)
	var sh := HBoxContainer.new()
	sh.add_theme_constant_override("separation", 4)
	_squad_bar.add_child(sh)
	for i in range(3):
		var cb := _btn("", "SquadCard_%d" % i, "select_unit", {"index": i}, "normal", 48)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.custom_minimum_size.x = 0
		cb.add_theme_font_size_override("font_size", 11)
		sh.add_child(cb)
		_squad_buttons.append(cb)

	# Hotbar bottom-center.
	_hotbar = PanelContainer.new()
	_hotbar.name = "Hotbar"
	_hotbar.mouse_filter = Control.MOUSE_FILTER_STOP
	_anchor(_hotbar, 0, 1, 1, 1, 340, -72, -364, -8)
	add_child(_hotbar)
	var hh := HBoxContainer.new()
	hh.add_theme_constant_override("separation", 4)
	_hotbar.add_child(hh)
	for spec in [
		["互动 E", "BtnHotInteract", "interact", {}],
		["急救 H", "BtnHotHeal", "quick_heal", {}],
		["脉冲 Q", "BtnPulse", "pulse", {}],
		["搬运 F", "BtnCarry", "carry", {}],
		["潜行 Z", "BtnStealth", "stealth", {}],
		["地图 M", "BtnHotMap", "open_map", {}],
	]:
		var hb := _btn(str(spec[0]), str(spec[1]), str(spec[2]), spec[3], "accent" if str(spec[1]) == "BtnPulse" else "normal", 46)
		hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.custom_minimum_size.x = 0
		hb.add_theme_font_size_override("font_size", 12)
		hh.add_child(hb)

	# Boss bar.
	_boss_box = PanelContainer.new()
	_boss_box.name = "BossBox"
	_boss_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(_boss_box, 0.5, 0, 0.5, 0, -205, 64, 205, 126)
	_boss_box.visible = false
	add_child(_boss_box)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 2)
	_boss_box.add_child(bv)
	_boss_title = U.make_label("装配监工·赫菲", 14, U.ORANGE, false)
	bv.add_child(_boss_title)
	_boss_bar = ProgressBar.new()
	_boss_bar.show_percentage = false
	_boss_bar.custom_minimum_size = Vector2(0, 12)
	bv.add_child(_boss_bar)
	_boss_core_bar = ProgressBar.new()
	_boss_core_bar.show_percentage = false
	_boss_core_bar.custom_minimum_size = Vector2(0, 8)
	bv.add_child(_boss_core_bar)
	_boss_sub = U.make_label("", 11, U.TEXT_DIM, false)
	bv.add_child(_boss_sub)

	# Toast stack (non-interactive).
	_toast_box = VBoxContainer.new()
	_toast_box.name = "ToastBox"
	_toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(_toast_box, 0.5, 0, 0.5, 0, -250, 132, 250, 215)
	add_child(_toast_box)

func _on_minimap_clicked(world_pos: Vector2) -> void:
	_emit("map_move_to", {"pos": world_pos})

func select_tab(tab: String) -> void:
	current_tab = tab
	_rebuild_content()

func refresh_now() -> void:
	_rebuild_content()

func _clear_box(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()

func _rebuild_content() -> void:
	if not _built or _content_box == null:
		return
	_clear_box(_content_box)
	_slot_bar_refs.clear()
	_refresh_header()
	match current_tab:
		"body":
			_build_body_tab()
		"bag":
			_build_bag_tab()
		"quest":
			_build_quest_tab()
		"party":
			_build_party_tab()

func _refresh_header() -> void:
	if world == null or not is_instance_valid(world):
		return
	var gs := get_node_or_null("/root/GameState")
	var scrap := int(world.call("get_wallet"))
	_scrap_label.text = "废料 %d" % scrap
	var gh := float(world.get("_game_hours"))
	_clock_label.text = "第%d天 %02d:%02d" % [int(_to_day_count()), int(floor(gh)), int(fmod(gh, 1.0) * 60.0)] if _to_day_count() > 1 else "%02d:%02d" % [int(floor(gh)), int(fmod(gh, 1.0) * 60.0)]
	var hero: Variant = world.call("get_selected_actor")
	if hero == null:
		_zone_label.text = "荒原"
		_unit_header.text = "无存活外出队员"
		return
	var hp: Vector2 = hero.get("position")
	_zone_label.text = _zone_name_at(hp)
	if gs != null:
		var sp: float = float(gs.call("effective_speed"))
		_clock_label.text += "  ⏸" if sp <= 0.0 else ("  %dx" % int(sp))
	var wname := str(hero.current_weapon().get("name", "徒手"))
	_unit_header.text = "%s Lv.%d  |  %s" % [str(hero.get("display_name")), int(hero.stats.get("level")), wname]

func _to_day_count() -> float:
	return 1.0 + floorf(float(world.get("_game_hours")) / 24.0)

func _zone_name_at(p: Vector2) -> String:
	if p.distance_to(Vector2(1050, 3400)) < 720:
		return "缝补站 · 安全区"
	if p.distance_to(Vector2(4650, 2050)) < 800:
		return "赤锈营地"
	if p.distance_to(Vector2(5200, 950)) < 850:
		return "装配医院"
	return "废料旷野"

func _selected_or_first() -> Variant:
	if world == null:
		return null
	return world.call("get_selected_actor")

func _build_body_tab() -> void:
	var u: Variant = _selected_or_first()
	if u == null:
		_content_box.add_child(U.make_label("当前没有可显示的角色。", 14, U.TEXT_DIM))
		return
	# Body diagram + selected slot summary side by side.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_content_box.add_child(row)
	var d := BodyDiagramScript.new()
	d.custom_minimum_size = Vector2(138, 148)
	d.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	d.select_slot(selected_slot)
	d.set_body(u.body)
	d.connect("slot_selected", Callable(self, "_on_diagram_slot"))
	row.add_child(d)

	var info: Dictionary = u.body.slot_info(selected_slot)
	var rv := VBoxContainer.new()
	rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rv.add_theme_constant_override("separation", 4)
	row.add_child(rv)
	rv.add_child(U.make_label(_slot_cn(selected_slot), 14, U.ORANGE, false))
	if bool(info.get("empty", true)):
		rv.add_child(U.make_label("状态：已缺失（断落）\n去装配台安装对应部位部件。", 12, U.BAD))
	else:
		rv.add_child(U.make_label("%s\n耐久 %d / %d" % [str(info.get("name")), int(info["hp"]), int(info["max_hp"])], 12, U.TEXT))
		rv.add_child(U.make_label("护甲 %.0f · %s" % [float(info.get("armor", 0)), U.material_label(str(info.get("material", "flesh")))], 11, U.TEXT_DIM))
		var mt := U.mods_text(info.get("mods", {}))
		if mt != "":
			rv.add_child(U.make_label(mt, 11, U.CYAN))

	for slot in ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg", "core"]:
		_add_slot_row(slot)
	# Target part preference.
	_content_box.add_child(U.make_label("手动指定集火部位（命中 -18%）", 12, U.TEXT_DIM, false))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	_content_box.add_child(grid)
	for t in [["auto", "自动"], ["head", "头"], ["torso", "躯干"], ["left_arm", "左臂"], ["right_arm", "右臂"], ["left_leg", "左腿"], ["right_leg", "右腿"], ["core", "芯核"]]:
		var is_cur := str(u.get("preferred_slot")) == str(t[0])
		var b := _btn(str(t[1]), "Aim_" + str(t[0]), "set_preferred_slot", {"slot": t[0]}, "accent" if is_cur else "normal", 28)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.x = 0
		b.tooltip_text = "芯核需先击毁目标躯干才能攻击" if str(t[0]) == "core" else "指定攻击该部位"
		grid.add_child(b)
	_content_box.add_child(U.make_label("提示：优先打手臂能削弱火力，打双腿能阻止逃跑；躯干归零后芯核暴露。", 11, U.TEXT_DIM))

func _on_diagram_slot(s: String) -> void:
	selected_slot = s
	_rebuild_content()

func _slot_cn(s: String) -> String:
	return str({"head":"头部","torso":"躯干","left_arm":"左臂","right_arm":"右臂","left_leg":"左腿","right_leg":"右腿","core":"芯核"}.get(s, s))

func _add_slot_row(slot: String) -> void:
	var u: Variant = _selected_or_first()
	if u == null:
		return
	var info: Dictionary = u.body.slot_info(slot)
	var card := U.make_card(U.WARN if selected_slot == slot else U.BORDER, 4)
	_content_box.add_child(card)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 4)
	card.add_child(h)
	var name_b := _btn(_slot_cn(slot), "SlotBtn_" + slot, "select_slot_local", {"slot": slot}, "flat", 26)
	name_b.custom_minimum_size.x = 48
	name_b.add_theme_font_size_override("font_size", 12)
	h.add_child(name_b)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(64, 14)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.max_value = maxf(1.0, float(info.get("max_hp", 1.0)))
	bar.value = float(info.get("hp", 0.0))
	bar.add_theme_stylebox_override("fill", U.box_style(U.ratio_color(float(info.get("ratio", 0.0))), U.ratio_color(float(info.get("ratio", 0.0))), 3, 0, 0, 0))
	h.add_child(bar)
	var hp_l := U.make_label("%d/%d" % [int(info.get("hp", 0)), int(info.get("max_hp", 0))], 11, U.TEXT, false)
	hp_l.custom_minimum_size.x = 54
	hp_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	h.add_child(hp_l)
	var heal_b := _btn("疗", "SlotHeal_" + slot, "heal_slot", {"slot": slot}, "normal", 25)
	heal_b.custom_minimum_size.x = 30
	heal_b.tooltip_text = "野外针对性急救该部位（0耐久损毁件请到装配台）"
	h.add_child(heal_b)
	_slot_bar_refs[slot] = {"bar": bar, "hp": hp_l}

func _build_bag_tab() -> void:
	var u: Variant = _selected_or_first()
	if u == null:
		return
	var wt := float(u.inventory.total_weight())
	var cap := float(u.derive_now().get("carry_capacity", 80.0))
	_content_box.add_child(U.make_label("负重 %.1f / %.0f kg  %s" % [wt, cap, "（超重减速）" if wt > cap else ""], 12, U.WARN if wt > cap else U.TEXT_DIM, false))
	var fh := HBoxContainer.new()
	fh.add_theme_constant_override("separation", 4)
	_content_box.add_child(fh)
	for f_item in [["all", "全部"], ["part", "部件"], ["weapon", "武器"], ["consumable", "耗材"]]:
		var fb := _btn(str(f_item[1]), "Filter_" + str(f_item[0]), "filter_bag", {"filter": f_item[0]}, "accent" if bag_filter == str(f_item[0]) else "flat", 26)
		fb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fb.custom_minimum_size.x = 0
		fh.add_child(fb)

	var ew := HBoxContainer.new()
	ew.add_theme_constant_override("separation", 4)
	_content_box.add_child(ew)
	ew.add_child(U.make_label("手持：" + str(u.current_weapon().get("name")), 12, U.CYAN))
	if not (u.get("equipped_weapon") as Dictionary).is_empty():
		var une := _btn("卸下", "BtnUnequipWeapon", "unequip_weapon", {}, "flat", 26)
		ew.add_child(une)

	var list: Variant = u.inventory.get_entries()
	if bag_filter != "all":
		list = u.inventory.get_entries(bag_filter if bag_filter != "consumable" else "", "")
		if bag_filter == "consumable":
			list.clear()
			for e in u.inventory.get_entries():
				if GameDataNameKind(str(e["id"])) in ["consumable", "quest"]:
					list.append(e)
	if list.is_empty():
		_content_box.add_child(U.make_label("背包里没有这一类物品。搜刮箱子或去商人处补给吧。", 12, U.TEXT_DIM))
	for e in list:
		var id := str(e["id"])
		var kind := GameDataNameKind(id)
		var tag: Variant = {"part": "[部]", "weapon": "[枪]", "consumable": "[耗]", "quest": "[任]"}.get(kind, "")
		var extra := (" ×%d" % int(e["count"])) if int(e["count"]) > 1 else ""
		if kind == "part":
			extra = " %d/%d" % [int(e["hp"]), int(e["max_hp"])]
		var uid := str(e["uid"])
		var b := _btn(tag + " " + GameDataName(id) + extra, "Item_" + uid, "select_bag_item", {"uid": uid}, "accent" if selected_bag_uid == uid else "flat", 28)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_content_box.add_child(b)
	# Selected item detail.
	var chosen: Dictionary = u.inventory.find_entry(selected_bag_uid) if selected_bag_uid != "" else {}
	if chosen.is_empty():
		return
	var id := str(chosen["id"])
	var kind := GameDataNameKind(id)
	var card := U.make_card(U.CYAN, 8)
	_content_box.add_child(card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 5)
	card.add_child(cv)
	cv.add_child(U.make_label(GameDataName(id), 14, U.ORANGE, false))
	cv.add_child(U.make_label(GameDataDesc(id), 12, U.TEXT))
	if kind == "part":
		var pdef := GameDataPart(str(id))
		var mt := U.mods_text(pdef.get("mods", {}))
		cv.add_child(U.make_label("槽位：%s · 护甲 %.0f · 重量 %.1fkg\n%s" % [_slot_cn(str(pdef.get("slot"))), float(pdef.get("armor", 0)), float(pdef.get("weight", 0)), mt], 11, U.CYAN))
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 4)
	cv.add_child(bh)
	# Primary action button depends on item category.
	if kind == "weapon":
		bh.add_child(_btn("装备", "BtnItemPrimary", "equip_weapon", {"uid": chosen["uid"]}, "accent", 30))
	elif kind == "part":
		bh.add_child(_btn("装配", "BtnItemPrimary", "open_part_assembly", {"uid": chosen["uid"], "slot": str(GameDataPart(id)["slot"])}, "accent", 30))
	elif kind == "consumable":
		bh.add_child(_btn("使用", "BtnItemPrimary", "use_item", {"uid": chosen["uid"]}, "accent", 30))
	if kind == "part":
		bh.add_child(_btn("预修", "BtnItemRepair", "repair_item", {"uid": chosen["uid"]}, "normal", 30))
	if kind != "quest":
		bh.add_child(_btn("放下", "BtnItemDrop", "drop_item", {"uid": chosen["uid"]}, "danger", 30))

func GameDataName(id: String) -> String:
	return str(load("res://scripts/core/game_data.gd").item_name(id))

func GameDataDesc(id: String) -> String:
	var gd = load("res://scripts/core/game_data.gd")
	gd.call("ensure_loaded")
	if gd.parts.has(id):
		return str(gd.parts[id].get("desc", ""))
	if gd.weapons.has(id):
		var w: Dictionary = gd.weapons[id]
		return "伤害 %.0f · 射程 %.0f · 穿透 %.0f · 间隔 %.2fs\n%s" % [float(w["damage"]), float(w["range"]), float(w["penetration"]), float(w["cooldown"]), str(w.get("desc", ""))]
	if gd.items.has(id):
		return str(gd.items[id].get("desc", ""))
	return ""

func GameDataPart(id: String) -> Dictionary:
	return load("res://scripts/core/game_data.gd").part_def(id)

func GameDataNameKind(id: String) -> String:
	return str(load("res://scripts/core/game_data.gd").item_kind(id))

func _build_quest_tab() -> void:
	if world == null:
		return
	var q: Node = world.get("quest")
	var obj: Dictionary = q.call("current_objective")
	_content_box.add_child(U.make_label("主线进度 %d / 5" % int(q.call("main_progress")), 14, U.ORANGE, false))
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.max_value = 5
	pb.value = int(q.call("main_progress"))
	pb.custom_minimum_size.y = 12
	_content_box.add_child(pb)
	for m in load("res://scripts/core/quest_manager.gd").MAIN_INFO:
		var done := bool(q.get("flags").get(str(m["key"]), false))
		var is_cur := str(m["key"]) == str(obj.get("key", ""))
		var col := U.GOOD if done else (U.ORANGE if is_cur else U.TEXT_DIM)
		var prefix := "✓ " if done else ("▶ " if is_cur else "○ ")
		_content_box.add_child(U.make_label(prefix + str(m["title"]), 12, col))
	var nav_card := U.make_card(U.ORANGE, 8)
	_content_box.add_child(nav_card)
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 6)
	nav_card.add_child(nv)
	nv.add_child(U.make_label(str(obj.get("title")), 14, U.ORANGE))
	nv.add_child(U.make_label(str(obj.get("desc")), 12, U.TEXT))
	var hero: Variant = _selected_or_first()
	var dist_m := int(hero.get("position").distance_to(obj.get("pos")) / 32.0) if hero != null else 0
	nv.add_child(U.make_label("距离目标约 %d 米" % dist_m, 11, U.CYAN, false))
	var bnav := _btn("自动前往目标", "BtnQuestNav", "navigate_quest", {}, "accent", 32)
	bnav.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nv.add_child(bnav)
	var bmap := _btn("区域地图 / 信标快行 [M]", "BtnOpenMapQuest", "open_map", {}, "normal", 30)
	bmap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nv.add_child(bmap)

	_content_box.add_child(U.make_label("支线委托", 13, U.CYAN, false))
	for s in [
		["medic_box", "医生的手术箱", "deliver_medic_or_go"],
		["rescue_lingqi", "荒原呼救", "rescue_go"],
		["camp_bounty", "商路清理", "bounty_go"],
	]:
		var sid := str(s[0])
		var card := U.make_card(U.BORDER, 6)
		_content_box.add_child(card)
		var sv := VBoxContainer.new()
		sv.add_theme_constant_override("separation", 4)
		card.add_child(sv)
		sv.add_child(U.make_label(str(s[1]), 12, U.GOOD if bool(q.call("is_side_done", sid)) else U.TEXT, false))
		sv.add_child(U.make_label(str(q.call("side_progress_text", sid)), 11, U.TEXT_DIM))
		var sb := _btn("前往 / 交付提示", "SideBtn_" + sid, "navigate_side", {"side": sid}, "flat", 26)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sv.add_child(sb)

	if not event_log.is_empty():
		_content_box.add_child(U.make_label("最近动态", 12, U.CYAN, false))
		for i in range(mini(5, event_log.size())):
			_content_box.add_child(U.make_label("· " + event_log[i], 11, U.TEXT_DIM))

func _build_party_tab() -> void:
	var u: Variant = _selected_or_first()
	if u == null:
		return
	var st: Node = u.stats
	_content_box.add_child(U.make_label("%s  Lv.%d  经验 %d/%d" % [str(u.get("display_name")), int(st.get("level")), int(st.get("xp")), int(st.call("xp_to_next", int(st.get("level"))))], 13, U.ORANGE, false))
	_content_box.add_child(U.make_label("可用属性点：%d（升级获得）" % int(st.get("attribute_points")), 12, U.CYAN if int(st.get("attribute_points")) > 0 else U.TEXT_DIM, false))
	for a in [["strength", "力量（近战/负重）"], ["agility", "敏捷（闪避/移速/攻速）"], ["perception", "感知（命中/暴击/射程）"], ["engineering", "工程（装配折扣/修理）"]]:
		var key := str(a[0])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_content_box.add_child(row)
		var l := U.make_label("%s：%d" % [str(a[1]), int(st.get("attrs")[key])], 11, U.TEXT, false)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var addb := _btn("＋", "Attr_" + key, "allocate_attr", {"attr": key}, "accent" if int(st.get("attribute_points")) > 0 else "flat", 26, 32)
		addb.disabled = int(st.get("attribute_points")) <= 0
		row.add_child(addb)

	var toggles := HBoxContainer.new()
	toggles.add_theme_constant_override("separation", 4)
	_content_box.add_child(toggles)
	toggles.add_child(_btn("驻守：%s" % ("开" if bool(u.get("hold_position")) else "关"), "BtnHold", "hold_toggle", {}, "flat", 28))
	toggles.add_child(_btn("潜行：%s" % ("开" if bool(u.get("stealth")) else "关"), "BtnStealthP", "stealth", {}, "flat", 28))
	toggles.add_child(_btn("搬运/放下", "BtnCarryP", "carry", {}, "flat", 28))

	# Nearby recruits.
	_content_box.add_child(U.make_label("附近可招募同伴", 12, U.CYAN, false))
	var any_recruit := false
	var hero_pos: Vector2 = u.get("position")
	for npc in world.get("actors"):
		if str(npc.get("role")) == "recruitable" and not bool(npc.get("recruited")) and not npc.call("is_dead"):
			var d: float = (npc.get("position") as Vector2).distance_to(hero_pos)
			if d <= 260.0:
				any_recruit = true
				var cost := int(load("res://scripts/core/game_data.gd").archetype(str(npc.get("archetype_id"))).get("recruit_cost", 0))
				if bool(world.get("quest").world_flags.get("anvil_free", false)):
					cost = 0
				var label := ("免费招募 " if cost == 0 else "招募（%d废料）" % cost) + str(npc.get("display_name"))
				var rb := _btn(label, "Recruit_" + str(npc.get("persistent_id")), "recruit", {"npc_id": str(npc.get("persistent_id"))}, "accent", 30)
				rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				_content_box.add_child(rb)
	if not any_recruit:
		_content_box.add_child(U.make_label("靠近缝补站的阿岚、铁砧即可招募。\n提示：阿岚免费；铁砧 40 废料（完成商路悬赏免费）。", 11, U.TEXT_DIM))

	_content_box.add_child(U.make_label("小队与后备名单（最多 3 人外出）", 12, U.CYAN, false))
	for m_u in world.get("actors"):
		if str(m_u.get("team")) == "squad" and bool(m_u.get("recruited")) and not m_u.call("is_dead"):
			var active := bool(m_u.get("active_party"))
			var rb := _btn("%s %s" % [str(m_u.get("display_name")), ("·换出休整" if active else "·换入外出")], "RosterBtn_" + str(m_u.get("persistent_id")), "roster_swap", {"unit_id": str(m_u.get("persistent_id"))}, "flat", 28)
			rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_content_box.add_child(rb)

func _process(delta: float) -> void:
	var dirty_toast := false
	for i in range(_toasts.size() - 1, -1, -1):
		_toasts[i]["ttl"] = float(_toasts[i]["ttl"]) - delta
		if float(_toasts[i]["ttl"]) <= 0.0:
			_toasts.remove_at(i)
			dirty_toast = true
	if dirty_toast:
		_render_toasts()
	_refresh_timer -= delta
	if _refresh_timer <= 0.0:
		_refresh_timer = 0.2
		_refresh_dynamic()
	queue_redraw()

func _render_toasts() -> void:
	if _toast_box == null:
		return
	_clear_box(_toast_box)
	for t in _toasts:
		var p := PanelContainer.new()
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_theme_stylebox_override("panel", U.box_style(Color(0.06, 0.08, 0.11, 0.88), t["color"], 5, 1, 10, 4))
		var l := U.make_label(str(t["text"]), 12, t["color"])
		p.add_child(l)
		_toast_box.add_child(p)

func _refresh_dynamic() -> void:
	if not _built or world == null or not is_instance_valid(world):
		return
	_refresh_header()
	var u: Variant = _selected_or_first()
	if u != null:
		for slot in _slot_bar_refs.keys():
			if not u.body.has_part(slot) and slot not in u.body.parts:
				continue
			var info: Dictionary = u.body.slot_info(slot)
			var refs: Dictionary = _slot_bar_refs[slot]
			var bar: ProgressBar = refs.get("bar")
			var hp_l: Label = refs.get("hp")
			if bar != null and is_instance_valid(bar):
				bar.max_value = maxf(1.0, float(info["max_hp"]))
				bar.value = float(info["hp"])
			if hp_l != null and is_instance_valid(hp_l):
				hp_l.text = ("缺失" if bool(info["empty"]) else ("%d/%d" % [int(info["hp"]), int(info["max_hp"])]))
	var list: Variant = world.call("active_party_units")
	for i in range(_squad_buttons.size()):
		var b := _squad_buttons[i]
		if i < list.size():
			var s_u = list[i]
			var wname := str(s_u.current_weapon().get("name", "徒手"))
			if wname.length() > 5:
				wname = wname.substr(0, 5)
			b.text = "%d %s\n%s %s" % [i + 1, str(s_u.get("display_name")), wname, "倒地" if s_u.call("is_downed") else ("Lv%d" % int(s_u.stats.get("level")))]
		else:
			b.text = "空位\n可招募同伴"

	# Boss bar visibility.
	var boss: Variant = world.call("find_actor_by_id", "boss_hefei")
	var hero: Variant = world.call("get_selected_actor")
	if boss != null and not boss.call("is_dead") and hero != null and (boss.get("position") as Vector2).distance_to(hero.get("position")) < 900.0:
		_boss_box.visible = true
		var t_inf: Dictionary = boss.body.slot_info("torso")
		var c_inf: Dictionary = boss.body.slot_info("core")
		_boss_bar.max_value = maxf(1.0, float(t_inf["max_hp"]))
		_boss_bar.value = float(t_inf["hp"])
		_boss_core_bar.max_value = maxf(1.0, float(c_inf["max_hp"]))
		_boss_core_bar.value = float(c_inf["hp"])
		var exposed := bool(boss.body.is_downed())
		_boss_sub.text = "芯核已暴露！集火芯核" if exposed else ("过载拆解阶段 · 躲避地面红圈" if int(boss.get("boss_phase")) >= 2 else "重炮压制阶段 · 可先打手臂")
	else:
		_boss_box.visible = false

func _draw() -> void:
	if world == null or not is_instance_valid(world) or not visible:
		return
	var q: Node = world.get("quest")
	if q == null:
		return
	var obj: Dictionary = q.call("current_objective")
	var target: Vector2 = obj.get("pos", Vector2(1050, 3400))
	var canvas_t := get_viewport().get_canvas_transform()
	var sp: Vector2 = canvas_t * target
	var vsz := get_viewport_rect().size
	# Keep objective marker out from underneath UI panels.
	var min_x := 224.0
	var max_x := maxf(min_x + 40.0, vsz.x - 372.0)
	var min_y := 132.0
	var max_y := maxf(min_y + 40.0, vsz.y - 90.0)
	var inside := sp.x >= min_x and sp.x <= max_x and sp.y >= min_y and sp.y <= max_y
	var draw_p := Vector2(clampf(sp.x, min_x, max_x), clampf(sp.y, min_y, max_y))
	var col := Color(0.98, 0.78, 0.28)
	if not inside:
		# Direction triangle pointing offscreen toward objective.
		var center := Vector2((min_x + max_x) * 0.5, (min_y + max_y) * 0.5)
		var dir := (sp - center).normalized()
		var side := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([draw_p + dir * 12, draw_p + side * 7 - dir * 4, draw_p - side * 7 - dir * 4]), col)
	else:
		draw_arc(draw_p, 12.0, 0, TAU, 24, Color(col, 0.65), 1.8, true)
	var hero: Variant = world.call("get_selected_actor")
	if hero != null:
		var meters := int((hero.get("position") as Vector2).distance_to(target) / 32.0)
		draw_string(U.font(), draw_p + Vector2(14, -10), "%s · %dm" % [str(obj.get("title", "目标")), meters], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
