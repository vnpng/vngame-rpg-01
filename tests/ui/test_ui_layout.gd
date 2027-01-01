extends GutTest

const HUD_SCRIPT := "res://scripts/ui/game_hud.gd"
const MODAL_SCRIPT := "res://scripts/ui/modal_layer.gd"
const DIAGRAM_SCRIPT := "res://scripts/ui/body_diagram.gd"
const THEME_SCRIPT := "res://scripts/ui/ui_theme.gd"
const WORLD_SCRIPT := "res://scripts/world/game_world.gd"

var _spy_calls: Array = []
var _shared_world: Node2D = null

func before_each() -> void:
	_spy_calls.clear()
	if _shared_world == null or not is_instance_valid(_shared_world):
		_shared_world = load(WORLD_SCRIPT).new()
		_shared_world.auto_simulate = false
		add_child(_shared_world)
		_shared_world.call("build_new_game", "normal", 909, "阿铁")

func after_each() -> void:
	# Always restore modal blocking on autoload so later tests run unpaused.
	var gs := get_node_or_null("/root/GameState")
	if gs != null:
		gs.set("modal_blocking", false)

func after_all() -> void:
	if _shared_world != null and is_instance_valid(_shared_world):
		_shared_world.free()
	_shared_world = null

func _spy(action: String, data: Dictionary) -> void:
	_spy_calls.append({"action": action, "data": data})

func test_ui_theme_and_body_diagram_click_regions() -> void:
	assert_true(ResourceLoader.exists(THEME_SCRIPT), "RED: ui_theme.gd missing")
	assert_true(ResourceLoader.exists(DIAGRAM_SCRIPT), "RED: body_diagram.gd missing")
	if not ResourceLoader.exists(THEME_SCRIPT) or not ResourceLoader.exists(DIAGRAM_SCRIPT):
		return
	var theme: Theme = load(THEME_SCRIPT).call("build_theme")
	assert_not_null(theme)
	assert_not_null(theme.default_font)
	var d = load(DIAGRAM_SCRIPT).new()
	d.size = Vector2(180, 170)
	add_child_autofree(d)
	d.call("set_body", (_shared_world.call("find_actor_by_id", "hero")).body)
	d.connect("slot_selected", func(s): _spy_calls.append({"slot": s}))
	for s in ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg", "core"]:
		var center: Vector2 = d.call("slot_center", s)
		assert_eq(String(d.call("slot_at_point", center)), s, "region maps to its own slot " + s)
		d.call("click_at", center)
	assert_gte(_spy_calls.size(), 7, "click_at emits slot_selected")

func test_hud_layout_across_resolutions() -> void:
	if not ResourceLoader.exists(HUD_SCRIPT):
		assert_true(false, "RED: game_hud.gd missing")
		return
	var sizes: Array[Vector2i] = [Vector2i(1152, 648), Vector2i(1440, 810), Vector2i(1920, 1080), Vector2i(1600, 900)]
	for sz in sizes:
		var vp := SubViewport.new()
		vp.size = sz
		add_child_autofree(vp)
		var hud = load(HUD_SCRIPT).new()
		vp.add_child(hud)
		hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hud.call("bind_world", _shared_world)
		await get_tree().process_frame
		await get_tree().process_frame
		var screen := Rect2(Vector2.ZERO, Vector2(sz))
		for ctrl_name in ["TopBar", "RightPanel", "SquadBar", "Hotbar", "MinimapBox"]:
			var c := hud.find_child(ctrl_name, true, false) as Control
			assert_not_null(c, ctrl_name + " exists at " + str(sz))
			if c != null and c.is_visible_in_tree():
				var r := c.get_global_rect()
				assert_gte(r.position.x, -1.0, ctrl_name + " left in bounds")
				assert_gte(r.position.y, -1.0, ctrl_name + " top in bounds")
				assert_lte(r.end.x, float(sz.x) + 1.0, ctrl_name + " right in bounds at " + str(sz) + " rect=" + str(r))
				assert_lte(r.end.y, float(sz.y) + 1.0, ctrl_name + " bottom in bounds at " + str(sz) + " rect=" + str(r))
		for btn_name in ["BtnPause", "BtnSpeed1", "BtnAssembly", "BtnMap", "TabBody", "TabBag", "TabQuest", "TabParty", "BtnPulse", "BtnInteract", "BtnSave"]:
			assert_not_null(hud.find_child(btn_name, true, false), "key control exists: " + btn_name)
		for tab in ["body", "bag", "quest", "party"]:
			hud.call("select_tab", tab)
			await get_tree().process_frame
			var box := hud.find_child("ContentVBox", true, false) as Node
			assert_not_null(box)
			if box != null:
				assert_gt(box.get_child_count(), 0, "tab has content: " + tab)
		vp.remove_child(hud)
		hud.free()
	
		await get_tree().process_frame

func test_modal_layers_open_close_and_bounds() -> void:
	if not ResourceLoader.exists(MODAL_SCRIPT):
		assert_true(false, "RED: modal_layer.gd missing")
		return
	var gs = get_node("/root/GameState")
	var vp := SubViewport.new()
	vp.size = Vector2i(1152, 648)
	add_child_autofree(vp)
	var m = load(MODAL_SCRIPT).new()
	vp.add_child(m)
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.call("bind_world", _shared_world)
	m.connect("modal_action", _spy)
	await get_tree().process_frame

	m.call("open_assembly")
	await get_tree().process_frame
	assert_true(bool(m.call("is_open")))
	assert_true(bool(gs.get("modal_blocking")))
	# Select left arm, click candidate part then AssembleConfirm -> emits assemble action.
	m.call("select_asm_slot", "left_arm")
	await get_tree().process_frame
	var part_btn: Button = null
	for b in m.find_children("AsmPart_*", "Button", true, false):
		part_btn = b
		break
	assert_not_null(part_btn, "starter spare left arm listed in assembly modal")
	if part_btn != null:
		part_btn.emit_signal("pressed")
		await get_tree().process_frame
		var confirm := m.find_child("AssembleConfirm", true, false) as Button
		assert_not_null(confirm)
		if confirm != null and not confirm.disabled:
			confirm.emit_signal("pressed")
			var found_asm := false
			for c in _spy_calls:
				if String(c["action"]) == "assemble" and String(c["data"].get("slot", "")) == "left_arm":
					found_asm = true
			assert_true(found_asm, "AssembleConfirm emits real assemble command")

	var screens := ["trade", "doctor", "map", "settings", "help", "pause", "saves"]
	for kind in screens:
		match kind:
			"trade": m.call("open_trade")
			"doctor": m.call("open_doctor")
			"map": m.call("open_map")
			"settings": m.call("open_settings")
			"help": m.call("open_help")
			"pause": m.call("open_pause")
			"saves": m.call("open_saves", "save")
		await get_tree().process_frame
		await get_tree().process_frame
		assert_true(bool(m.call("is_open")), kind + " modal open")
		var panel := m.find_child("ModalPanel", true, false) as Control
		assert_not_null(panel, kind + " has ModalPanel")
		if panel != null:
			var r := panel.get_global_rect()
			assert_gte(r.position.x, -2.0, kind + " panel left within screen: " + str(r))
			assert_lte(r.end.x, 1154.0, kind + " panel right within screen: " + str(r))
			assert_gte(r.position.y, -2.0, kind + " panel top within screen")
			assert_lte(r.end.y, 650.0, kind + " panel bottom within screen")
		m.call("close_all")
		assert_false(bool(m.call("is_open")))
		assert_false(bool(gs.get("modal_blocking")))

	await get_tree().process_frame
