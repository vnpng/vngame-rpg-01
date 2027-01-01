extends Node2D

const U = preload("res://scripts/ui/ui_theme.gd")
const HUDScript = preload("res://scripts/ui/game_hud.gd")
const ModalScript = preload("res://scripts/ui/modal_layer.gd")
const WorldScript = preload("res://scripts/world/game_world.gd")
const SaveCoordScript = preload("res://scripts/core/game_save_coordinator.gd")
const GameDataScript = preload("res://scripts/core/game_data.gd")

var world: Node2D = null
var camera: Camera2D = null
var ui_layer: CanvasLayer = null
var hud: Control = null
var modal: Control = null
var saver: RefCounted = null

var mode: String = "title"
var free_camera: bool = false
var middle_dragging: bool = false
var camera_zoom: float = 1.0

var _pending_interact: Dictionary = {}
var _pending_auto_open: String = ""
var _pending_check_timer: float = 0.0
var _last_auto_pause_ms: int = -10000
var _demo_clock: float = 0.0
var _rng := RandomNumberGenerator.new()

func _gs() -> Node:
	return get_node_or_null("/root/GameState")

func _audio() -> Node:
	return get_node_or_null("/root/AudioManager")

func _ready() -> void:
	_rng.seed = 991177
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_min_size(Vector2i(1152, 648))
	var gs := _gs()
	if gs != null and gs.has_method("ensure_input_map"):
		gs.call("ensure_input_map")
	if gs != null and gs.has_signal("settings_changed"):
		gs.connect("settings_changed", Callable(self, "_on_settings_changed"))

	world = WorldScript.new()
	world.name = "GameWorld"
	world.auto_simulate = true
	add_child(world)

	camera = Camera2D.new()
	camera.name = "MainCamera"
	camera.position = Vector2(1050, 3400)
	camera.zoom = Vector2.ONE
	camera.position_smoothing_enabled = false
	add_child(camera)
	camera.make_current()

	ui_layer = CanvasLayer.new()
	ui_layer.name = "UI"
	ui_layer.layer = 5
	add_child(ui_layer)

	hud = HUDScript.new()
	hud.name = "HUD"
	ui_layer.add_child(hud)

	modal = ModalScript.new()
	modal.name = "ModalLayer"
	if gs != null:
		modal.set("game_state", gs)
	ui_layer.add_child(modal)

	modal.set("world", world)
	hud.call("bind_world", world)
	modal.call("bind_world", world)
	hud.connect("ui_command", Callable(self, "_on_hud_command"))
	modal.connect("modal_action", Callable(self, "_on_modal_action"))
	world.connect("toast_requested", Callable(self, "show_toast"))
	world.connect("autosave_requested", Callable(self, "_on_world_autosave"))
	world.connect("victory_completed", Callable(self, "_on_world_victory"))
	world.connect("all_squad_dead", Callable(self, "_on_world_all_dead"))
	if world.has_signal("squad_hit"):
		world.connect("squad_hit", Callable(self, "_on_squad_hit"))

	saver = SaveCoordScript.new()
	saver.set("main", self)

	world.call("build_demo_world")
	_sync_damage_setting()
	_call_audio("set_music_track", ["title"])
	modal.call("open_title")

	if OS.get_cmdline_user_args().has("--autostart"):
		start_new_game("normal", 20270101, "阿铁")

func start_new_game(diff: String = "normal", seed_value: int = -1, hero_name: String = "阿铁") -> void:
	if seed_value <= 0:
		seed_value = int(Time.get_unix_time_from_system()) % 100000 + _rng.randi_range(100, 99999)
	modal.call("close_all")
	_pending_interact.clear()
	_pending_auto_open = ""
	free_camera = false
	middle_dragging = false
	camera_zoom = 1.0
	mode = "playing"

	world.set("demo_mode", false)
	world.auto_simulate = true
	world.call("build_new_game", diff, seed_value, hero_name)
	var gs := _gs()
	if gs != null:
		gs.call("set_modal_blocking", false)
		gs.call("set_speed_index", 1)
		gs.set("play_time", 0.0)
	_sync_damage_setting()

	hud.visible = true
	hud.call("bind_world", world)
	hud.call("select_tab", "body")
	camera.position = world.call("get_hero_position")
	camera.offset = Vector2.ZERO
	camera.zoom = Vector2.ONE * camera_zoom
	camera.make_current()
	_call_audio("set_music_track", ["wastes"])
	show_toast("欢迎来到锈躯荒原！按 E 修复身旁信号终端，找阿岚免费组队，按 B 可立刻装上背包里的铆接左臂。", U.CYAN)
	if saver != null:
		saver.call("autosave", true)

func return_to_title() -> void:
	if mode == "playing" and saver != null:
		saver.call("save_to_slot", 1, true)
	mode = "title"
	modal.call("close_all")
	hud.visible = false
	_pending_interact.clear()
	_pending_auto_open = ""
	world.auto_simulate = true
	world.call("build_demo_world")
	camera.position = Vector2(1050, 3400)
	camera.offset = Vector2.ZERO
	camera.zoom = Vector2(1.05, 1.05)
	_call_audio("set_music_track", ["title"])
	modal.call("open_title")

func open_assembly_modal(preset: Dictionary = {}) -> void:
	modal.call("open_assembly", preset)

func open_trade_modal() -> void:
	modal.call("open_trade")

func handle_escape() -> void:
	if modal.call("is_open"):
		if str(modal.get("open_kind")) == "title":
			return
		modal.call("on_close_button")
		if mode == "playing" and not bool(modal.call("is_open")) and _all_active_dead():
			modal.call("open_defeat")
		return
	if mode == "playing":
		modal.call("open_pause")

func save_to_slot(slot: int) -> bool:
	if saver == null:
		return false
	return bool(saver.call("save_to_slot", slot, false))

func load_from_slot(slot: int) -> bool:
	if saver == null:
		return false
	return bool(saver.call("load_from_ref", slot))

func apply_loaded_world(data: Dictionary, used_backup: bool) -> bool:
	if world == null:
		return false
	var ok := bool(world.call("restore_save_data", data))
	if not ok:
		show_toast("读档数据校验未通过，当前游戏保持不变。", U.BAD)
		return false
	mode = "playing"
	world.auto_simulate = true
	modal.call("close_all")
	var gs := _gs()
	if gs != null:
		gs.call("set_modal_blocking", false)
		gs.call("set_speed_index", 1)
	hud.visible = true
	hud.call("bind_world", world)
	_pending_interact.clear()
	_pending_auto_open = ""
	free_camera = false
	camera_zoom = 1.0
	camera.zoom = Vector2.ONE
	camera.position = world.call("get_hero_position")
	_sync_damage_setting()
	_call_audio("set_music_track", ["wastes"])
	if used_backup:
		show_toast("已读取存档（主存档曾损坏，已自动恢复上一份 .bak 备份）。", U.WARN)
	else:
		show_toast("读取存档成功。", U.GOOD)
	return true

func show_toast(text: String, color: Color = U.CYAN) -> void:
	if text == "":
		return
	if hud != null and hud.has_method("push_toast"):
		hud.call("push_toast", text, color)

func _show_res(res: Dictionary) -> void:
	if res.is_empty() or bool(res.get("toast_done", false)):
		return
	var ok := bool(res.get("ok", true))
	var text := str(res.get("message", ""))
	if text == "" or (not ok and res.has("reason")):
		text = str(res.get("reason", text))
	if text != "":
		show_toast(text, U.GOOD if ok else (U.WARN if bool(res.get("need_confirm", false)) else U.BAD))

func _all_active_dead() -> bool:
	if world == null:
		return false
	var list: Array = world.call("active_party_units")
	if list.is_empty():
		return false
	for u in list:
		if not u.call("is_dead"):
			return false
	return true

func _sync_damage_setting() -> void:
	var gs := _gs()
	var show_num := true
	if gs != null:
		show_num = bool(gs.settings.get("damage_numbers", true))
	world.call("set_damage_numbers_visible", show_num)

func _on_settings_changed() -> void:
	_sync_damage_setting()

func _call_audio(method_name: String, args: Array = []) -> void:
	var a := _audio()
	if a != null and a.has_method(method_name):
		a.callv(method_name, args)

func _on_world_autosave() -> void:
	if mode == "playing" and saver != null:
		saver.call("autosave", true)

func _on_world_victory() -> void:
	if mode != "playing":
		return
	var gs := _gs()
	if gs != null:
		gs.set("victory_achieved", true)
	# Refresh the active save with victory state before showing summary.
	if saver != null:
		saver.call("save_to_slot", 1, true)
	var q: Node = world.get("quest")
	var diff_cn := "流浪者（标准）"
	if gs != null:
		diff_cn = str(GameDataScript.balance.get("difficulty", {}).get(str(gs.get("difficulty")), {"name": "流浪者（标准）"}).get("name", "流浪者（标准）"))
	var names: Array[String] = []
	for u in world.call("active_party_units"):
		if not u.call("is_dead"):
			names.append(str(u.get("display_name")))
	var replaced := int(q.stats.get("limbs_replaced", 0))
	var detached := int(q.stats.get("limbs_detached", 0))
	var badge := "荒原缝补师"
	if detached == 0:
		badge = "零断肢传奇 · 全身而退"
	elif replaced >= 4:
		badge = "钢铁裁缝 · 义体宗师"
	modal.call("open_victory", {
		"play_time": float(world.get("_play_time")),
		"difficulty": diff_cn,
		"kills": int(q.stats.get("kills", 0)),
		"replaced": replaced,
		"detached": detached,
		"survivors": "、".join(names),
		"title_badge": badge,
	})
	_call_audio("play_sfx", ["level_up"])

func _on_world_all_dead() -> void:
	if mode == "playing":
		modal.call("open_defeat")

func _on_squad_hit() -> void:
	var gs := _gs()
	if gs == null or not bool(gs.settings.get("auto_pause_hit", false)):
		return
	if int(gs.get("speed_index")) == 0:
		return
	var now := Time.get_ticks_msec()
	if now - _last_auto_pause_ms < 3000:
		return
	_last_auto_pause_ms = now
	gs.call("set_speed_index", 0)
	show_toast("受到攻击：受击自动暂停已触发（按空格继续）", U.WARN)

# --- Frame updates & camera ---

func _physics_process(_delta: float) -> void:
	if world == null:
		return
	world.set("player_input_vector", Vector2.ZERO)
	world.set("player_input_actor_id", "")
	if mode != "playing" or bool(modal.call("is_open")):
		return
	var gs := _gs()
	if gs != null and float(gs.call("effective_speed")) <= 0.0:
		return
	var foc := get_viewport().gui_get_focus_owner()
	if foc is LineEdit:
		return
	var dir := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if dir.length_squared() > 0.01:
		world.set("player_input_vector", dir)
		world.set("player_input_actor_id", String(world.get("selected_unit_id")))

func _process(delta: float) -> void:
	_demo_clock += delta
	if camera == null:
		return
	if mode == "title":
		camera.position = Vector2(1050, 3400) + Vector2(sin(_demo_clock * 0.24) * 95.0, cos(_demo_clock * 0.19) * 50.0)
		camera.zoom = camera.zoom.lerp(Vector2(1.08, 1.08), minf(1.0, delta * 2.0))
		return
	if mode != "playing":
		return
	var gs := _gs()
	var sim_running := true
	if gs != null:
		sim_running = float(gs.call("effective_speed")) > 0.0
	if not free_camera and not middle_dragging:
		var sel: Variant = world.call("get_selected_actor")
		if sel != null:
			camera.position = camera.position.lerp(sel.get("position"), minf(1.0, delta * 8.0))
	camera.zoom = camera.zoom.lerp(Vector2.ONE * camera_zoom, minf(1.0, delta * 10.0))
	var shake := float(world.get("shake_amount"))
	if shake > 0.05 and sim_running and bool(gs.settings.get("screen_shake", true)) and gs != null:
		camera.offset = Vector2(_rng.randf_range(-shake, shake), _rng.randf_range(-shake, shake))
	else:
		camera.offset = Vector2.ZERO

	_pending_check_timer -= delta
	if _pending_check_timer <= 0.0:
		_pending_check_timer = 0.12
		_check_pending_actions()

func _check_pending_actions() -> void:
	if modal.call("is_open"):
		return
	var sel: Variant = world.call("get_selected_actor")
	if sel == null or sel.call("is_dead") or sel.call("is_downed"):
		_pending_interact.clear()
		return
	if _pending_auto_open == "assembly":
		if bool(world.call("is_near_assembly_bench", sel.get("position"))):
			_pending_auto_open = ""
			open_assembly_modal()
			return
	if _pending_interact.is_empty():
		return
	var d: Dictionary = _pending_interact
	var target_pos: Vector2 = d.get("pos", sel.get("position"))
	var reach := 100.0
	var kind := str(d.get("kind", "obj"))
	if kind == "obj":
		var obj: Dictionary = world.call("find_interactable", str(d.get("id", "")))
		if obj.is_empty():
			_pending_interact.clear()
			return
		target_pos = obj["pos"]
		if str(obj["kind"]) == "assembly":
			reach = 150.0
		elif str(obj["kind"]) == "gate":
			reach = 120.0
	elif kind == "npc":
		var npc: Variant = world.call("find_actor_by_id", str(d.get("id", "")))
		if npc == null or npc.call("is_dead"):
			_pending_interact.clear()
			return
		target_pos = npc.get("position")
		reach = 100.0
	if (sel.get("position") as Vector2).distance_to(target_pos) <= reach:
		_pending_interact.clear()
		if kind == "npc":
			_handle_action_result(world.call("interact_nearest", sel))
		else:
			_handle_action_result(world.call("interact_by_id", sel, str(d.get("id", ""))))

# --- Input routing ---

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and middle_dragging and mode == "playing":
		camera.position -= (event as InputEventMouseMotion).relative / maxf(0.2, camera_zoom)
		free_camera = true
		get_viewport().set_input_as_handled()
		return

	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		if k.physical_keycode == KEY_ESCAPE or event.is_action_pressed("pause_menu"):
			handle_escape()
			get_viewport().set_input_as_handled()
			return
		if modal.call("is_open") or mode != "playing":
			return
		var foc := get_viewport().gui_get_focus_owner()
		if foc is LineEdit:
			return
		if _handle_hotkey(event):
			get_viewport().set_input_as_handled()
		return


func _input(event: InputEvent) -> void:
	if mode != "playing":
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			middle_dragging = mb.pressed
			if mb.pressed:
				free_camera = true
			return
		if not mb.pressed:
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_zoom = clampf(camera_zoom + 0.1, 0.65, 1.6)
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_zoom = clampf(camera_zoom - 0.1, 0.65, 1.6)
			get_viewport().set_input_as_handled()
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			# Skip if a real interactive UI control is under the cursor (buttons, panels, tabs).
			var hovered := get_viewport().gui_get_hovered_control()
			if hovered != null and _is_interactive_ui(hovered):
				return
			if modal.call("is_open"):
				return
			var world_pos: Vector2 = get_viewport().get_canvas_transform().affine_inverse() * mb.position
			_handle_world_click(world_pos, mb.shift_pressed)
			get_viewport().set_input_as_handled()

func _is_interactive_ui(c: Control) -> bool:
	var cur: Node = c
	while cur != null and cur is Control:
		var ctrl := cur as Control
		if ctrl.mouse_filter == Control.MOUSE_FILTER_STOP:
			return true
		if ctrl == hud or ctrl == modal:
			break
		cur = ctrl.get_parent()
	return false

func _handle_hotkey(event: InputEvent) -> bool:
	var gs := _gs()
	if gs == null:
		return false
	if event.is_action_pressed("tactical_pause"):
		gs.call("toggle_pause")
		hud.call("refresh_now")
		return true
	if event.is_action_pressed("speed_down"):
		gs.call("adjust_speed", -1)
		return true
	if event.is_action_pressed("speed_up"):
		gs.call("adjust_speed", 1)
		return true
	if event.is_action_pressed("interact"):
		do_interact()
		return true
	if event.is_action_pressed("quick_heal"):
		_on_hud_command("quick_heal", {})
		return true
	if event.is_action_pressed("assembly"):
		open_assembly_modal()
		return true
	if event.is_action_pressed("pulse"):
		_on_hud_command("pulse", {})
		return true
	if event.is_action_pressed("reload"):
		_on_hud_command("reload", {})
		return true
	if event.is_action_pressed("carry"):
		_on_hud_command("carry", {})
		return true
	if event.is_action_pressed("hold_toggle"):
		_on_hud_command("hold_toggle", {})
		return true
	if event.is_action_pressed("stealth_toggle"):
		_on_hud_command("stealth", {})
		return true
	if event.is_action_pressed("map_toggle"):
		if str(modal.get("open_kind")) == "map":
			modal.call("close_all")
		else:
			modal.call("open_map")
		return true
	if event.is_action_pressed("free_camera"):
		free_camera = not free_camera
		show_toast("镜头模式：" + ("自由观察（中键拖动，C 恢复跟随）" if free_camera else "跟随当前角色"), U.CYAN)
		return true
	if event.is_action_pressed("cycle_unit"):
		_cycle_unit()
		return true
	if event.is_action_pressed("select_1"):
		_select_party_index(0)
		return true
	if event.is_action_pressed("select_2"):
		_select_party_index(1)
		return true
	if event.is_action_pressed("select_3"):
		_select_party_index(2)
		return true
	if event.is_action_pressed("quick_save"):
		save_to_slot(1)
		return true
	if event.is_action_pressed("quick_load"):
		load_from_slot(1)
		return true
	return false

func _handle_world_click(world_pos: Vector2, shift: bool) -> void:
	var sel: Variant = world.call("get_selected_actor")
	if sel == null or sel.call("is_dead"):
		return
	# Click enemy to attack (works for both left and right button).
	var best_enemy: Variant = null
	var best_d := 34.0
	for u in world.get("actors"):
		if u == null or u.call("is_dead") or not bool(world.call("is_hostile", sel, u)):
			continue
		var d: float = (u.get("position") as Vector2).distance_to(world_pos)
		if d < best_d:
			best_d = d
			best_enemy = u
	if best_enemy != null:
		world.call("command_attack", sel, best_enemy)
		show_toast("集火目标：%s（右侧“部位”页可指定攻击部位）" % str(best_enemy.get("display_name")), U.ORANGE)
		return

	# Click interactable / NPC / loot bag: walk over and auto-interact.
	var found_obj: Dictionary = {}
	var fd := 34.0
	for obj in world.get("interactables"):
		var d2: float = (obj["pos"] as Vector2).distance_to(world_pos)
		if d2 < fd:
			fd = d2
			found_obj = obj
	if not found_obj.is_empty():
		_queue_walk_interact("obj", str(found_obj["id"]), found_obj["pos"])
		return
	for l in world.get("ground_loot"):
		if (l["pos"] as Vector2).distance_to(world_pos) <= 34.0:
			_queue_walk_interact("obj", str(l["id"]), l["pos"])
			return
	for npc in world.get("actors"):
		if str(npc.get("team")) == "civilian" or (str(npc.get("role")) == "recruitable" and not npc.call("is_dead")):
			if (npc.get("position") as Vector2).distance_to(world_pos) <= 34.0:
				_queue_walk_interact("npc", str(npc.get("persistent_id")), npc.get("position"))
				return

	# Plain ground move.
	world.call("command_move", sel, world_pos, shift)

func _queue_walk_interact(kind: String, id: String, target_pos: Vector2) -> void:
	var sel: Variant = world.call("get_selected_actor")
	_pending_interact = {"kind": kind, "id": id, "pos": target_pos}
	world.call("command_move", sel, target_pos + Vector2(0, 12), false)
	_check_pending_actions()

# --- Shared actions ---

func do_interact() -> void:
	if mode != "playing":
		return
	var sel: Variant = world.call("get_selected_actor")
	if sel == null:
		return
	_pending_interact.clear()
	_handle_action_result(world.call("interact_nearest", sel))

func _handle_action_result(res: Dictionary) -> void:
	_show_res(res)
	if res.has("modal") and str(res["modal"]) != "":
		match str(res["modal"]):
			"assembly":
				modal.call("open_assembly")
			"trade":
				modal.call("open_trade")
			"doctor":
				modal.call("open_doctor")
			"loot":
				modal.call("open_loot", {"loot_id": res.get("loot_id", "")})
			"stash":
				modal.call("open_stash")
			"map":
				modal.call("open_map")
			"recruit":
				modal.call("open_recruit", str(res.get("npc_id", "")))
	if hud != null:
		hud.call("refresh_now")

func _cycle_unit() -> void:
	var ids: Array = world.get("active_party_ids")
	if ids.is_empty():
		return
	var idx := ids.find(str(world.get("selected_unit_id")))
	idx = (idx + 1) % ids.size()
	world.set("selected_unit_id", str(ids[idx]))
	hud.call("refresh_now")

func _select_party_index(index: int) -> void:
	var ids: Array = world.get("active_party_ids")
	if index >= 0 and index < ids.size():
		world.set("selected_unit_id", str(ids[index]))
		hud.call("refresh_now")

func _navigate_to(pos: Vector2) -> void:
	var sel: Variant = world.call("get_selected_actor")
	if sel == null:
		return
	world.call("command_move", sel, pos, false)
	show_toast("已下达自动寻路指令，途中可随时点地或按 WASD 改变路线。", U.CYAN)

# --- HUD command dispatcher ---

func _on_hud_command(action: String, payload: Dictionary) -> void:
	var gs := _gs()
	var sel: Variant = world.call("get_selected_actor")
	match action:
		"interact":
			do_interact()
		"open_assembly":
			open_assembly_modal()
		"open_map":
			if str(modal.get("open_kind")) == "map":
				modal.call("close_all")
			else:
				modal.call("open_map")
		"open_help":
			modal.call("open_help")
		"open_saves":
			modal.call("open_saves", "save")
		"open_pause":
			modal.call("open_pause")
		"toggle_pause":
			if gs != null:
				gs.call("toggle_pause")
			hud.call("refresh_now")
		"set_speed":
			if gs != null:
				gs.call("set_speed_index", int(payload.get("index", 1)))
			hud.call("refresh_now")
		"select_unit":
			_select_party_index(int(payload.get("index", 0)))
		"map_move_to":
			_navigate_to(payload.get("pos", Vector2.ZERO))
		"quick_heal":
			if sel != null:
				_handle_action_result(world.call("field_heal", sel))
		"heal_slot":
			if sel != null:
				_handle_action_result(world.call("field_heal", sel, str(payload.get("slot", ""))))
		"pulse":
			if sel != null:
				_handle_action_result(world.call("use_pulse", sel))
		"carry":
			_toggle_carry(sel)
		"reload":
			if sel != null:
				if bool(sel.call("start_reload")):
					show_toast("开始换弹……", U.CYAN)
				else:
					show_toast("无需换弹或背包没有弹药", U.TEXT_DIM)
		"stealth":
			if sel != null:
				sel.set("stealth", not bool(sel.get("stealth")))
				show_toast("潜行：" + ("开启（移速降低、敌人更难发现）" if bool(sel.get("stealth")) else "关闭"), U.CYAN)
		"hold_toggle":
			if sel != null:
				sel.set("hold_position", not bool(sel.get("hold_position")))
				show_toast(str(sel.get("display_name")) + ("：原地驻守" if bool(sel.get("hold_position")) else "：跟随小队"), U.CYAN)
		"set_preferred_slot":
			if sel != null:
				sel.set("preferred_slot", str(payload.get("slot", "auto")))
				hud.call("refresh_now")
		"equip_weapon":
			if sel != null:
				var ok := bool(sel.call("equip_weapon_from_inventory", str(payload.get("uid", ""))))
				show_toast("已更换手持武器" if ok else "无法装备该武器", U.GOOD if ok else U.BAD)
			hud.call("refresh_now")
		"unequip_weapon":
			if sel != null and bool(sel.call("unequip_weapon")):
				show_toast("已卸下武器（弹匣弹药已退回背包）", U.CYAN)
			hud.call("refresh_now")
		"use_item":
			if sel != null:
				_show_res(world.call("use_backpack_item", sel, str(payload.get("uid", ""))))
			hud.call("refresh_now")
		"open_part_assembly":
			open_assembly_modal({"slot": str(payload.get("slot", "left_arm")), "uid": str(payload.get("uid", ""))})
		"repair_item":
			if sel != null:
				_handle_action_result(world.call("repair_backpack_entry", sel, str(payload.get("uid", ""))))
		"drop_item":
			if sel != null:
				_show_res(world.call("drop_backpack_entry", sel, str(payload.get("uid", ""))))
			hud.call("refresh_now")
		"navigate_quest":
			if bool(payload.get("close_modal", false)):
				modal.call("close_all")
			_navigate_to(world.get("quest").call("objective_position"))
		"navigate_side":
			_navigate_side(str(payload.get("side", "")))
		"allocate_attr":
			if sel != null and bool(sel.stats.call("allocate_point", str(payload.get("attr", "strength")))):
				_call_audio("play_sfx", ["ui_confirm"])
			hud.call("refresh_now")
		"recruit":
			if sel != null:
				_handle_action_result(world.call("try_recruit", sel, str(payload.get("npc_id", ""))))
		"roster_swap":
			_handle_action_result(world.call("roster_swap", str(payload.get("unit_id", ""))))

func _toggle_carry(sel: Variant) -> void:
	if sel == null:
		return
	if sel.get("carried_actor") != null:
		sel.call("stop_carry")
		show_toast("已放下伤员。", U.CYAN)
		return
	for u in world.get("actors"):
		if u != sel and u.call("is_downed") and not u.call("is_dead") and (u.get("position") as Vector2).distance_to(sel.get("position")) <= 75.0:
			if bool(sel.call("start_carry", u)):
				show_toast("已背起" + str(u.get("display_name")) + "（移速降低，再按 F 放下）", U.CYAN)
			return
	show_toast("附近 75 像素内没有可背起的倒地伤员。", U.TEXT_DIM)

func _navigate_side(side: String) -> void:
	var q: Node = world.get("quest")
	var pos := Vector2(1050, 3400)
	match side:
		"medic_box":
			pos = Vector2(3350, 3650) if int(world.call("party_item_count", "surgical_case")) <= 0 else Vector2(880, 3470)
		"rescue_lingqi":
			pos = Vector2(2150, 3050)
		"camp_bounty":
			pos = Vector2(1230, 3480) if bool(q.get("stats").get("bandit_kills_total", 0) >= 5) else Vector2(4650, 2050)
	_navigate_to(pos)

# --- Modal action dispatcher ---

func _on_modal_action(action: String, data: Dictionary) -> void:
	match action:
		"new_game":
			start_new_game(str(data.get("difficulty", "normal")), -1, str(data.get("name", "阿铁")))
		"continue_game":
			saver.call("continue_latest")
		"return_title":
			return_to_title()
		"quit_game":
			get_tree().quit()
		"close_modal":
			if modal.get("open_kind") == "victory":
				modal.call("close_all")
			elif _all_active_dead():
				modal.call("open_defeat")
			else:
				modal.call("close_all")
		"open_saves":
			modal.call("open_saves", str(data.get("mode", "save")))
		"open_help":
			modal.call("open_help")
		"open_settings":
			modal.call("open_settings")
		"open_pause":
			modal.call("open_pause")
		"save_game":
			var ok_save := save_to_slot(int(data.get("slot", 1)))
			if modal.call("is_open"):
				modal.call("refresh_after_action", {"ok": ok_save, "message": "已保存到所选槽位" if ok_save else "保存失败"})
		"load_game":
			var ok_load: bool = saver.call("load_from_ref", data.get("ref", 1))
			if not ok_load and modal.call("is_open"):
				modal.call("show_inline_error", "所选槽位没有可用存档（或版本不兼容）")
		"save_settings":
			var gs := _gs()
			if gs != null:
				gs.call("update_settings", data.get("settings", {}))
			show_toast("设置已保存并生效。", U.GOOD)
			modal.call("on_close_button")
		"assemble":
			_modal_assemble(data)
		"bench_repair":
			var op: Variant = _unit_or_sel(str(data.get("operator_id", "")))
			var target: Variant = _unit_or_sel(str(data.get("target_unit_id", "")))
			if op != null and target != null:
				var rr: Dictionary = world.call("bench_repair_slot", op, target, str(data.get("slot", "torso")), bool(data.get("full", false)))
				modal.call("refresh_after_action", rr)
				hud.call("refresh_now")
		"navigate_bench":
			modal.call("close_all")
			var sel: Variant = world.call("get_selected_actor")
			if sel != null:
				var bench: Dictionary = world.call("nearest_assembly_bench", sel.get("position"))
				if not bench.is_empty():
					world.call("command_move", sel, bench["pos"], false)
					_pending_auto_open = "assembly"
					show_toast("正在自动前往最近的装配台，抵达后自动打开装配界面。", U.CYAN)
		"buy_item":
			var buyer: Variant = _unit_or_sel(str(data.get("unit_id", "")))
			if buyer != null:
				var br: Dictionary = world.call("buy_from_shop", str(data.get("uid", "")), buyer, int(data.get("qty", 1)))
				_show_res(br)
				modal.call("refresh_after_action", br)
				hud.call("refresh_now")
		"sell_item":
			var seller: Variant = _unit_or_sel(str(data.get("unit_id", "")))
			if seller != null:
				var sr: Dictionary = world.call("sell_to_shop", seller, str(data.get("uid", "")))
				_show_res(sr)
				modal.call("refresh_after_action", sr)
				hud.call("refresh_now")
		"clinic":
			var dr: Dictionary = world.call("use_doctor_service", world.call("get_selected_actor"), str(data.get("mode", "body")))
			modal.call("refresh_after_action", dr)
			hud.call("refresh_now")
		"deliver_medic":
			_deliver_medic()
		"recruit":
			var rec: Dictionary = world.call("try_recruit", world.call("get_selected_actor"), str(data.get("npc_id", "")))
			if bool(rec.get("ok", false)):
				modal.call("close_all")
			else:
				modal.call("show_inline_error", str(rec.get("reason", "无法招募")))
			_show_res(rec)
			hud.call("refresh_now")
		"loot_take":
			var taker: Variant = _unit_or_sel(str(data.get("unit_id", "")))
			var lr: Dictionary = world.call("take_loot_item", str(data.get("loot_id", "")), str(data.get("uid", "")), taker)
			_show_res(lr)
			modal.call("refresh_after_action", lr)
			hud.call("refresh_now")
		"loot_take_all":
			var taker2: Variant = _unit_or_sel(str(data.get("unit_id", "")))
			var la: Dictionary = world.call("take_loot_all", str(data.get("loot_id", "")), taker2)
			_show_res(la)
			modal.call("refresh_after_action", la)
			hud.call("refresh_now")
		"stash":
			var st: Dictionary = world.call("stash_transfer", world.call("get_selected_actor"), str(data.get("uid", "")), bool(data.get("to_stash", true)))
			_show_res(st)
			modal.call("refresh_after_action", st)
			hud.call("refresh_now")
		"fast_travel":
			var ft: Dictionary = world.call("fast_travel_to_beacon", str(data.get("beacon_id", "base")))
			if bool(ft.get("ok", false)):
				modal.call("close_all")
				camera.position = world.call("get_hero_position")
			_show_res(ft)
			hud.call("refresh_now")
		"map_move_to":
			if modal.call("is_open"):
				modal.call("close_all")
			_navigate_to(data.get("pos", Vector2.ZERO))
		"navigate_quest":
			modal.call("close_all")
			_navigate_to(world.get("quest").call("objective_position"))
		"emergency_evac":
			var ev: Dictionary = world.call("emergency_evacuate")
			if bool(ev.get("ok", false)):
				modal.call("close_all")
				camera.position = world.call("get_hero_position")
			_show_res(ev)
			hud.call("refresh_now")

func _unit_or_sel(id: String) -> Variant:
	if world == null:
		return null
	if id != "":
		var u: Variant = world.call("find_actor_by_id", id)
		if u != null:
			return u
	return world.call("get_selected_actor")

func _modal_assemble(data: Dictionary) -> void:
	var op: Variant = _unit_or_sel(str(data.get("operator_id", "")))
	var target: Variant = _unit_or_sel(str(data.get("target_unit_id", "")))
	if op == null or target == null:
		return
	var r: Dictionary = world.call("bench_assemble", op, target, str(data.get("slot", "")), str(data.get("uid", "")), bool(data.get("confirm_core", false)))
	# World already emits toast with result; keep inline modal message synchronized without double toast.
	r["toast_done"] = true
	modal.call("refresh_after_action", r)
	hud.call("refresh_now")

func _deliver_medic() -> void:
	var sel: Variant = world.call("get_selected_actor")
	var doc: Variant = world.call("find_actor_by_id", "npc_doctor")
	if sel == null or doc == null or (sel.get("position") as Vector2).distance_to(doc.get("position")) > 180.0:
		modal.call("show_inline_error", "需要白芷医生本人在身旁才能交付")
		return
	var r: Dictionary = world.get("quest").call("deliver_medic_box", world.call("party_invs"), true)
	if bool(r.get("ok", false)):
		world.call("grant_squad_xp", int(r.get("xp", 0)))
	_show_res(r)
	modal.call("refresh_after_action", r)
	hud.call("refresh_now")
