class_name GameModalLayer
extends Control

signal modal_action(action: String, payload: Dictionary)

const U = preload("res://scripts/ui/ui_theme.gd")
const PanelsScript = preload("res://scripts/ui/modal_panels.gd")
const SaveScript = preload("res://scripts/core/save_system.gd")

var world: Node2D = null
var game_state: Node = null
var open_kind: String = ""

var asm_unit_id: String = "hero"
var asm_slot: String = "left_arm"
var asm_selected_uid: String = ""
var selected_item_uid: String = ""
var trade_filter: String = "all"
var loot_id: String = ""
var recruit_npc_id: String = ""
var trade_buyer_id: String = ""
var side_hint: String = ""

var _is_open: bool = false
var _built: bool = false
var _return_kind: String = ""
var _want_w: float = 920.0
var _want_h: float = 640.0
var _settings_draft: Dictionary = {}
var _saves_mode: String = "save"
var _prev_open_kind: String = ""
var _prev_return_kind: String = ""

var _dim: ColorRect
var _panel: PanelContainer
var _title_label: Label
var _close_btn: Button
var _message_label: Label
var _confirm_box: PanelContainer
var _confirm_label: Label
var _body_scroll: ScrollContainer
var _body_box: VBoxContainer
var _panels: RefCounted

func _ready() -> void:
	theme = U.build_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	if game_state == null:
		game_state = get_node_or_null("/root/GameState")
	_build_frame()
	_panels = PanelsScript.new()
	_panels.set("modal", self)

func bind_world(w: Node2D) -> void:
	world = w
	if not _built:
		_build_frame()
		_panels = PanelsScript.new()
		_panels.set("modal", self)

func is_open() -> bool:
	return _is_open

func _build_frame() -> void:
	if _built:
		return
	_built = true
	theme = U.build_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	_dim = ColorRect.new()
	_dim.name = "ModalDim"
	_dim.color = Color(0.02, 0.03, 0.05, 0.62)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_dim)

	_panel = PanelContainer.new()
	_panel.name = "ModalPanel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel", U.box_style(Color(0.09, 0.115, 0.15, 0.98), U.BORDER_BRIGHT, 10, 2, 14, 12))
	add_child(_panel)

	var root_v: Variant = VBoxContainer.new()
	root_v.name = "ModalRootVBox"
	root_v.add_theme_constant_override("separation", 8)
	root_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel.add_child(root_v)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	root_v.add_child(head)
	_title_label = U.make_label("", 20, U.ORANGE, false)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_title_label)
	_close_btn = U.make_button("关闭 Esc", "BtnCloseModal", 32)
	_close_btn.pressed.connect(Callable(self, "on_close_button"))
	head.add_child(_close_btn)

	_message_label = U.make_label("", 12, U.CYAN, true)
	_message_label.name = "ModalMessageLabel"
	_message_label.visible = false
	root_v.add_child(_message_label)

	_confirm_box = PanelContainer.new()
	_confirm_box.name = "CoreConfirmBox"
	_confirm_box.visible = false
	_confirm_box.add_theme_stylebox_override("panel", U.box_style(Color(0.32, 0.20, 0.08, 0.98), U.WARN, 6, 1, 10, 6))
	root_v.add_child(_confirm_box)
	var ch := HBoxContainer.new()
	ch.add_theme_constant_override("separation", 8)
	_confirm_box.add_child(ch)
	_confirm_label = U.make_label("更换芯核会将意识迁移到新核心，确认继续？", 12, U.WARN)
	_confirm_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch.add_child(_confirm_label)
	var yes_b := U.make_button("确认迁移意识", "CoreConfirmYes", 30, "orange")
	yes_b.pressed.connect(Callable(self, "_confirm_core_yes"))
	ch.add_child(yes_b)
	var no_b := U.make_button("取消", "CoreConfirmCancel", 30, "flat")
	no_b.pressed.connect(Callable(self, "_confirm_core_no"))
	ch.add_child(no_b)

	_body_scroll = ScrollContainer.new()
	_body_scroll.name = "ModalBodyScroll"
	_body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_v.add_child(_body_scroll)

	_body_box = VBoxContainer.new()
	_body_box.name = "ModalBodyVBox"
	_body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_box.add_theme_constant_override("separation", 8)
	_body_scroll.add_child(_body_box)

func _fit_panel() -> void:
	if _panel == null:
		return
	var vs := get_viewport().get_visible_rect().size
	if vs.x < 100.0 or vs.y < 100.0:
		vs = Vector2(1152, 648)
	var w := minf(_want_w, vs.x - 28.0)
	var h := minf(_want_h, vs.y - 28.0)
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 0.5
	_panel.anchor_bottom = 0.5
	_panel.offset_left = -w * 0.5
	_panel.offset_right = w * 0.5
	_panel.offset_top = -h * 0.5
	_panel.offset_bottom = h * 0.5
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH

func _begin(kind: String, title_text: String, want_w: float = 920.0, want_h: float = 640.0, remember_return: bool = true) -> void:
	_build_frame()
	if _panels == null:
		_panels = PanelsScript.new()
		_panels.set("modal", self)
	if remember_return:
		if kind in ["settings", "help", "saves"]:
			if open_kind in ["title", "pause"]:
				_return_kind = open_kind
			elif _return_kind != "title":
				_return_kind = "game"
		else:
			_return_kind = "game"
	open_kind = kind
	_is_open = true
	_want_w = want_w
	_want_h = want_h
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.visible = true
	_panel.visible = true
	_title_label.text = title_text
	_close_btn.visible = kind not in ["title", "defeat"]
	_message_label.visible = false
	_message_label.text = ""
	_confirm_box.visible = false
	_fit_panel()
	_set_blocking(true)
	_clear_body()
	_rebuild_body()
	call_deferred("_focus_first")
	_play_click()

func _set_blocking(on: bool) -> void:
	var gs := game_state if game_state != null else get_node_or_null("/root/GameState")
	if gs != null:
		gs.call("set_modal_blocking", on)

func _clear_body() -> void:
	for c in _body_box.get_children():
		_body_box.remove_child(c)
		c.queue_free()

func _focus_first() -> void:
	if not _is_open or not is_inside_tree():
		return
	for b in _body_box.find_children("*", "Button", true, false):
		var btn := b as Button
		if btn != null and btn.is_visible_in_tree() and not btn.disabled:
			btn.grab_focus()
			return

func _play_click() -> void:
	var a := get_node_or_null("/root/AudioManager")
	if a != null:
		a.call("play_sfx", "ui_click")

func emit_action(action: String, payload: Dictionary = {}) -> void:
	if action == "__local_none__":
		return
	emit_signal("modal_action", action, payload.duplicate(true))

func _emit_p(action: String, payload: Dictionary) -> void:
	emit_signal("modal_action", action, payload.duplicate(true))

func on_close_button() -> void:
	if not _is_open:
		return
	if open_kind in ["settings", "help", "saves"] and _return_kind in ["pause", "title"]:
		var dest := _return_kind
		if dest == "pause":
			open_pause()
		else:
			open_title()
		return
	close_all()

func close_all() -> void:
	_is_open = false
	open_kind = ""
	_return_kind = ""
	visible = false
	if _panel != null:
		_panel.visible = false
	_set_blocking(false)

func show_inline_error(text: String, good: bool = false) -> void:
	_message_label.text = text
	_message_label.add_theme_color_override("font_color", U.GOOD if good else U.BAD)
	_message_label.visible = true

func refresh_after_action(res: Dictionary = {}) -> void:
	if not _is_open:
		return
	if open_kind == "loot" and world != null:
		var found := false
		for l in world.get("ground_loot"):
			if str(l.get("id", "")) == loot_id:
				found = true
		if not found:
			close_all()
			return
	if bool(res.get("need_confirm", false)):
		_confirm_box.visible = true
		_confirm_label.text = str(res.get("reason", "更换芯核需确认意识迁移"))
		show_inline_error(str(res.get("reason", "请确认")), false)
	else:
		_confirm_box.visible = false
		if res.has("message") and str(res["message"]) != "":
			show_inline_error(str(res["message"]), bool(res.get("ok", false)))
		elif res.has("reason") and not bool(res.get("ok", true)):
			show_inline_error(str(res["reason"]), false)
	_rebuild_body()
	call_deferred("_focus_first")

func _confirm_core_yes() -> void:
	if open_kind != "assembly":
		return
	var op_id := asm_operator_id()
	emit_action("assemble", {"operator_id": op_id, "target_unit_id": asm_unit_id, "slot": asm_slot, "uid": asm_selected_uid, "confirm_core": true})

func _confirm_core_no() -> void:
	_confirm_box.visible = false
	show_inline_error("已取消芯核迁移", true)

func asm_operator_id() -> String:
	if world != null and world.get("selected_unit_id") != null:
		return str(world.get("selected_unit_id"))
	return asm_unit_id

func select_asm_slot(slot: String) -> void:
	asm_slot = slot
	if asm_selected_uid != "" and world != null:
		var op: Variant = world.call("find_actor_by_id", asm_operator_id())
		if op != null:
			var e: Dictionary = op.inventory.find_entry(asm_selected_uid)
			if e.is_empty() or str(load("res://scripts/core/game_data.gd").part_def(str(e["id"])).get("slot", "")) != slot:
				asm_selected_uid = ""
	_rebuild_body()

func open_title() -> void:
	_begin("title", "锈 躯 ： 荒 原", 700, 660, false)
	_return_kind = "title"
	_close_btn.visible = false

func open_pause() -> void:
	_begin("pause", "游戏已暂停 · 菜单", 500, 600, true)
	_return_kind = "pause"

func open_saves(mode: String = "save") -> void:
	_saves_mode = mode
	_begin("saves", "保存进度" if mode == "save" else "读取存档", 680, 600, true)

func open_settings() -> void:
	_settings_draft = (game_state.get("settings") as Dictionary).duplicate(true) if game_state != null else SaveScript.default_settings()
	_begin("settings", "设置 · 声音与显示辅助", 640, 620, true)

func open_help() -> void:
	_begin("help", "操作与荒原生存手册", 920, 650, true)

func open_assembly(preset: Dictionary = {}) -> void:
	asm_unit_id = str(preset.get("unit_id", asm_unit_id if asm_unit_id != "" else "hero"))
	if preset.has("slot"):
		asm_slot = str(preset["slot"])
	asm_selected_uid = str(preset.get("uid", ""))
	if asm_unit_id == "":
		asm_unit_id = "hero"
	_begin("assembly", "义体装配台 · 身体部件替换与修复", 1060, 690, true)
	_confirm_box.visible = false

func open_trade() -> void:
	_begin("trade", "老铁杂货铺 · 废料交易与义体补给", 1060, 680, true)

func open_doctor() -> void:
	_begin("doctor", "白芷诊所 · 手术与芯核维护", 760, 580, true)

func open_recruit(npc_id: String) -> void:
	recruit_npc_id = npc_id
	_begin("recruit", "招募同伴", 620, 540, true)

func open_loot(payload: Dictionary = {}) -> void:
	loot_id = str(payload.get("loot_id", ""))
	_begin("loot", "搜刮战利品与可拆部件", 920, 630, true)

func open_stash() -> void:
	_begin("stash", "缝补站共享物资仓库", 960, 640, true)

func open_map() -> void:
	_begin("map", "荒原区域地图 · 寻路与信标快行", 1080, 710, true)

func open_victory(stats_data: Dictionary = {}) -> void:
	set_meta("victory_stats", stats_data)
	_begin("victory", "胜利 · 荒原的新秩序", 760, 620, false)
	_return_kind = "game"

func open_defeat() -> void:
	_begin("defeat", "小队覆灭 · 芯核全部熄灭", 680, 540, false)
	_close_btn.visible = false

func _rebuild_body() -> void:
	if not _built or _body_box == null:
		return
	_clear_body()
	match open_kind:
		"title":
			_build_title()
		"pause":
			_build_pause()
		"saves":
			_build_saves()
		"settings":
			_build_settings()
		"help":
			_build_help()
		"victory":
			_build_victory()
		"defeat":
			_build_defeat()
		_:
			_panels.call("build", open_kind)

func _mb(text: String, name_s: String, action: String, data: Dictionary = {}, kind: String = "normal", h: float = 36.0) -> Button:
	var b := U.make_button(text, name_s, h, kind)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.x = 0
	b.clip_text = true
	b.pressed.connect(Callable(self, "_emit_p").bind(action, data.duplicate(true)))
	_body_box.add_child(b)
	return b

func _build_title() -> void:
	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation", 20)
	_body_box.add_child(layout)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_stretch_ratio = 1.25
	left.add_theme_constant_override("separation", 10)
	layout.add_child(left)
	var eng := U.make_label("RUSTBODY  ·  WASTELAND", 17, U.CYAN, false)
	left.add_child(eng)
	left.add_child(U.make_label("失去手臂，不等于失去明天。", 23, Color(0.98, 0.86, 0.68)))
	left.add_child(U.make_label("荒原历 219 年，缝合与拆解是同一件事的两面。\n你的身体有七个独立部件：手臂断了换机械臂，腿被打烂先打断追兵。\n带领最多三人的小队，在废料旷野捡零件、换义体，攻入装配医院夺回中枢芯核。", 13, U.TEXT_DIM))

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_stretch_ratio = 1.0
	right.add_theme_constant_override("separation", 9)
	layout.add_child(right)
	right.add_child(U.make_label("主角名字", 12, U.TEXT_DIM, false))
	var name_edit := LineEdit.new()
	name_edit.name = "HeroNameInput"
	name_edit.text = str(get_meta("hero_name_draft", "阿铁"))
	name_edit.max_length = 12
	name_edit.custom_minimum_size.y = 36
	name_edit.text_changed.connect(func(t): set_meta("hero_name_draft", t))
	right.add_child(name_edit)

	right.add_child(U.make_label("难度", 12, U.TEXT_DIM, false))
	var diff_opt := OptionButton.new()
	diff_opt.name = "DifficultySelect"
	diff_opt.custom_minimum_size.y = 36
	diff_opt.add_item("拾荒者（轻松 · 敌人伤害低）", 0)
	diff_opt.add_item("流浪者（标准 · 推荐）", 1)
	diff_opt.add_item("锈铁（残酷 · 高压生存）", 2)
	diff_opt.selected = int(get_meta("diff_idx_draft", 1))
	diff_opt.item_selected.connect(func(idx): set_meta("diff_idx_draft", idx))
	right.add_child(diff_opt)

	var play_b := U.make_button("开始新的旅程", "BtnNewGame", 46, "orange")
	play_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_b.pressed.connect(func():
		var diffs := ["easy", "normal", "hard"]
		var idx := clampi(int(get_meta("diff_idx_draft", 1)), 0, 2)
		var nm := str(get_meta("hero_name_draft", "阿铁")).strip_edges()
		if nm == "":
			nm = "阿铁"
		emit_action("new_game", {"difficulty": diffs[idx], "name": nm})
	)
	right.add_child(play_b)

	var has_save := _has_any_save()
	var cont_b := U.make_button("继续最近存档", "BtnContinue", 40, "accent")
	cont_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cont_b.disabled = not has_save
	cont_b.pressed.connect(func(): emit_action("continue_game", {}))
	right.add_child(cont_b)
	_local_btn(right, "读取存档", "BtnLoadGame", "open_saves", {"mode": "load"}, "normal", 36)
	_local_btn(right, "操作与机制手册", "BtnHelpTitle", "open_help", {}, "normal", 36)
	_local_btn(right, "设置", "BtnSettingsTitle", "open_settings", {}, "normal", 36)
	_local_btn(right, "退出游戏", "BtnQuitGame", "quit_game", {}, "danger", 36)

func _local_btn(parent: Control, text: String, name_s: String, action: String, data: Dictionary, kind: String, h: float) -> Button:
	var b := U.make_button(text, name_s, h, kind)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.x = 0
	b.pressed.connect(Callable(self, "_emit_p").bind(action, data.duplicate(true)))
	parent.add_child(b)
	return b

func _build_pause() -> void:
	_mb("继续游戏（Esc）", "BtnResumeGame", "close_modal", {}, "accent", 42)
	_mb("保存游戏到槽位...", "BtnPauseSave", "open_saves", {"mode": "save"}, "normal", 38)
	_mb("读取存档...", "BtnPauseLoad", "open_saves", {"mode": "load"}, "normal", 38)
	_mb("紧急撤回缝补站（损失 20% 废料与外件耐久）", "BtnPauseEvac", "emergency_evac", {}, "orange", 38)
	_mb("设置（音量 / 镜头震动 / 自动暂停）", "BtnPauseSettings", "open_settings", {}, "normal", 36)
	_mb("操作与身体机制手册", "BtnPauseHelp", "open_help", {}, "normal", 36)
	_mb("保存并返回标题", "BtnPauseTitle", "return_title", {}, "danger", 36)

func _slot_path(slot_ref: Variant) -> String:
	if str(slot_ref) == "autosave":
		return "user://saves/autosave.json"
	return "user://saves/slot_%d.json" % int(slot_ref)

func _has_any_save() -> bool:
	for p in ["user://saves/autosave.json", "user://saves/slot_1.json", "user://saves/slot_2.json", "user://saves/slot_3.json"]:
		if bool(SaveScript.load_from_path(p).get("ok", false)):
			return true
	return false

func _build_saves() -> void:
	_body_box.add_child(U.make_label("存档保存在系统用户数据目录（user://saves），写入采用临时文件 + 上一份备份（.bak），异常断电不会直接毁掉旧档。", 12, U.TEXT_DIM))
	var entries: Array = []
	if _saves_mode == "load":
		entries.append({"ref": "autosave", "title": "自动存档（主线推进 / 定时安全存档）"})
	for i in range(1, 4):
		entries.append({"ref": i, "title": "手动槽位 %d" % i})
	for item in entries:
		var p := _slot_path(item["ref"])
		var loaded: Dictionary = SaveScript.load_from_path(p)
		var info_txt := "（空槽位）"
		if bool(loaded.get("ok", false)):
			var d: Dictionary = loaded["data"]
			info_txt = "%s · 废料 %d · 主线 %d/5 · 外出 %d 人" % [str(d.get("saved_at", "")), int(d.get("wallet_scrap", 0)), _quest_main_progress_from(d), (d.get("active_party_ids", []) as Array).size()]
			if bool(loaded.get("used_backup", false)):
				info_txt += " [备份恢复]"
		var card := U.make_card(U.BORDER, 8)
		_body_box.add_child(card)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(v)
		v.add_child(U.make_label(str(item["title"]), 14, U.ORANGE, false))
		v.add_child(U.make_label(info_txt, 11, U.TEXT_DIM))
		var ref: Variant = item["ref"]
		if _saves_mode == "save":
			if typeof(ref) == TYPE_INT:
				var sb := U.make_button("保存到此槽", "SaveSlot_%d" % int(ref), 34, "accent")
				sb.pressed.connect(Callable(self, "_emit_p").bind("save_game", {"slot": ref}))
				row.add_child(sb)
		else:
			var lb := U.make_button("读取此档", "Load_" + str(ref), 34, "accent")
			lb.disabled = not bool(loaded.get("ok", false))
			lb.pressed.connect(Callable(self, "_emit_p").bind("load_game", {"ref": ref}))
			row.add_child(lb)

func _quest_main_progress_from(d: Dictionary) -> int:
	var flags: Dictionary = (d.get("quest", {}) as Dictionary).get("flags", {})
	var c := 0
	for k in ["terminal_on", "power_installed", "captain_key", "boss_defeated", "central_core_installed"]:
		if bool(flags.get(k, false)):
			c += 1
	return c

func _build_settings() -> void:
	_body_box.add_child(U.make_label("拖动滑条后点击底部“保存并生效”。所有设置立即持久化，不受游戏读档影响。", 12, U.TEXT_DIM))
	var m_row := HBoxContainer.new()
	_body_box.add_child(m_row)
	m_row.add_child(U.make_label("音乐音量", 14, U.TEXT, false))
	var ms := HSlider.new()
	ms.name = "SliderMusic"
	ms.min_value = 0.0
	ms.max_value = 1.0
	ms.step = 0.05
	ms.value = float(_settings_draft.get("music_volume", 0.65))
	ms.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ms.custom_minimum_size.y = 28
	m_row.add_child(ms)
	_settings_draft["music_volume"] = ms.value

	var s_row := HBoxContainer.new()
	_body_box.add_child(s_row)
	s_row.add_child(U.make_label("音效音量", 14, U.TEXT, false))
	var ss := HSlider.new()
	ss.name = "SliderSfx"
	ss.min_value = 0.0
	ss.max_value = 1.0
	ss.step = 0.05
	ss.value = float(_settings_draft.get("sfx_volume", 0.8))
	ss.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ss.custom_minimum_size.y = 28
	s_row.add_child(ss)
	_settings_draft["sfx_volume"] = ss.value

	for spec in [["screen_shake", "镜头震动反馈"], ["damage_numbers", "显示浮动伤害数字"], ["auto_pause_hit", "受到攻击时自动战术暂停"], ["colorblind", "色觉辅助（血条额外高对比标记）"]]:
		var key := str(spec[0])
		var tb := U.make_button("", "Toggle_" + key, 34)
		_update_toggle_text(tb, str(spec[1]), bool(_settings_draft.get(key, false)))
		tb.pressed.connect(func():
			_settings_draft[key] = not bool(_settings_draft.get(key, false))
			_update_toggle_text(tb, str(spec[1]), bool(_settings_draft.get(key, false)))
		)
		_body_box.add_child(tb)

	var apply_b := U.make_button("保存设置并生效", "BtnSettingsApply", 40, "accent")
	apply_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	apply_b.pressed.connect(func():
		_settings_draft["music_volume"] = ms.value
		_settings_draft["sfx_volume"] = ss.value
		emit_action("save_settings", {"settings": _settings_draft.duplicate(true)})
	)
	_body_box.add_child(apply_b)

func _update_toggle_text(b: Button, label: String, on: bool) -> void:
	b.text = "%s：%s（点击切换）" % [label, "开启" if on else "关闭"]

func _build_help() -> void:
	var sections := [
		["一、常用操作（鼠标左键与右键功能相同）", "• 点地面：移动当前角色（Shift+左键追加路径点）；点敌人：追击并集火；点远处箱子/商人/装配台：自动走过去并互动。\n• WASD：直接移动当前角色；滚轮缩放镜头；C 切换自由镜头（中键拖动平移）。\n• Space：战术暂停/继续；顶栏 1x/2x/3x 调速；Tab 或 1/2/3 切换外出队员；小地图或大地图点击可直接自动寻路。\n• E 互动｜H 快速急救｜B 装配台｜Q 战术脉冲（10秒冷却）｜F 背起/放下倒地队友｜R 换弹｜Z 潜行｜V 驻守｜M 大地图与信标快行｜F5/F9 快速存读档｜Esc 菜单/关弹窗。"],
		["二、七部位规则（敌我完全相同）", "• 角色没有笼统总血条：头、躯干、左臂、右臂、左腿、右腿各有独立耐久与护甲；芯核是最后的中枢。\n• 躯干完好时芯核不会受击；手动点芯核会被拒绝。躯干耐久归零会倒地并暴露芯核，同时芯核每秒因休克损失 2.2 耐久。\n• 断臂：单手武器仍能用剩下那只手，双手武器只剩一臂时命中与伤害下降、间隔变长；双臂全失效则不能持武器，只能移动、急救和放 Q 脉冲。\n• 断腿：单腿损毁移速大降；双腿失效只能爬行。头部损毁不死，但命中 -32、视野减半以上。只有芯核归零才会永久死亡。"],
		["三、断落、拾回、急救与换装", "• 砍刀/电骨锯或高伤害过杀会把手臂、腿或头直接打落！掉在地上的部件会以低耐久保存在战利品里，可拾回背包预修再装。\n• 血肉部件怕出血和酸液，用医疗凝胶修理；金属义体抗出血不怕酸，用维修包修；电弧器对金属义体有 1.5 倍伤害。\n• H 野外急救优先级：倒地躯干封创 → 止血 → 最重的非核心部件。0 耐久的损毁部件要到装配台原位修复或换件。\n• 在装配台按 B：换下的完好部件保留当前耐久退回背包；损毁旧件拆解成废料；新装部件保留它在背包里的耐久（不会免费回满血）。\n• 换芯核属于意识迁移，需要二次确认且当前芯核必须存活；已死亡角色无法靠换芯复活。"],
		["四、主线、生存与制胜技巧", "• 开局：出生在主装配台旁（背包有一条铆接左臂可立刻换上！），按 E 修复信号终端，免费招募阿岚。变电站拿能源组件 → 赤锈营地杀队长拿密钥 → 南门开医院 → 击败装配监工 → 回终端上传芯核。各里程碑可乱序完成。\n• 战斗诀窍：用暂停指定打枪手的持枪手臂；打断追兵双腿；躯干破了再瞄芯核。Boss 断掉手臂会废掉重铆炮。\n• 抗酸提示：血肉腿过酸液池会掉耐久，金属腿不怕。野外缺钱就去挖废铁堆（会刷新）。\n• 全小队倒地但芯核未死时，可以等紧急维生电容、队友急救，或打开菜单“紧急撤回缝补站”保命。"],
	]
	for sec in sections:
		var card := U.make_card(U.BORDER, 10)
		_body_box.add_child(card)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		card.add_child(v)
		v.add_child(U.make_label(str(sec[0]), 15, U.ORANGE))
		v.add_child(U.make_label(str(sec[1]), 13, U.TEXT))

func _build_victory() -> void:
	var vs: Dictionary = get_meta("victory_stats", {}) as Dictionary
	_body_box.add_child(U.make_label("中枢芯核已接入缝补站网络。医院的机械霸权结束了——而你的故事还能继续。", 16, U.CYAN))
	var secs := maxf(1.0, float(vs.get("play_time", 0.0)))
	_body_box.add_child(U.make_label(
		"通关用时：%d 分 %d 秒\n难度：%s\n击败敌人数：%d\n完成身体替换：%d 次\n打断/断落部件：%d 件\n外出幸存队员：%s" % [
			int(secs) / 60,
			int(secs) % 60,
			str(vs.get("difficulty", "流浪者")),
			int(vs.get("kills", 0)),
			int(vs.get("replaced", 0)),
			int(vs.get("detached", 0)),
			str(vs.get("survivors", "阿铁")),
		], 14, U.TEXT))
	_body_box.add_child(U.make_label("称号：" + str(vs.get("title_badge", "荒原缝补师")), 16, U.ORANGE))
	_mb("继续自由探索荒原", "BtnVictoryContinue", "close_modal", {}, "accent", 42)
	_mb("再来一局（新随机种子）", "BtnVictoryNew", "new_game", {"difficulty": "normal", "name": "阿铁"}, "normal", 36)
	_mb("返回标题画面", "BtnVictoryTitle", "return_title", {}, "danger", 36)

func _build_defeat() -> void:
	_body_box.add_child(U.make_label("外出小队的所有成员芯核都已熄灭。废土不会因为某个人倒下而停止转动，但你可以从另一个时间点重来。", 14, U.TEXT))
	var can_auto := bool(SaveScript.load_from_path("user://saves/autosave.json").get("ok", false))
	var auto_b := U.make_button("读取自动存档", "BtnLoadAutosave", 40, "accent")
	auto_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	auto_b.disabled = not can_auto
	auto_b.pressed.connect(Callable(self, "_emit_p").bind("load_game", {"ref": "autosave"}))
	_body_box.add_child(auto_b)
	_mb("读取手动槽位 1", "BtnDefeatLoad1", "load_game", {"ref": 1}, "normal", 36)
	_mb("读取存档列表...", "BtnDefeatLoads", "open_saves", {"mode": "load"}, "normal", 36)
	_mb("返回标题画面", "BtnDefeatTitle", "return_title", {}, "danger", 36)

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _panel != null and _panel.visible:
		_fit_panel()
