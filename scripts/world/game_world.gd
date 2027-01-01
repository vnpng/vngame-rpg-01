class_name GameWorld
extends Node2D

signal toast_requested(text: String, color: Color)
signal ui_request(kind: String, payload: Dictionary)
signal autosave_requested
signal victory_completed
signal all_squad_dead
signal damage_popup(pos: Vector2, text: String, color: Color)
signal order_changed
signal squad_hit

const GameDataScript = preload("res://scripts/core/game_data.gd")
const CombatScript = preload("res://scripts/core/combat_resolver.gd")
const MedicalScript = preload("res://scripts/core/medical_service.gd")
const SaveScript = preload("res://scripts/core/save_system.gd")
const QuestScript = preload("res://scripts/core/quest_manager.gd")
const InvScript = preload("res://scripts/core/inventory_component.gd")
const ActorScript = preload("res://scripts/actors/unit_actor.gd")
const AIScript = preload("res://scripts/actors/ai_brain.gd")
const NavScript = preload("res://scripts/world/world_navigator.gd")
const CanvasScript = preload("res://scripts/world/world_canvas.gd")

const MAP_SIZE: Vector2 = Vector2(6400, 4600)
const SAVE_VERSION: int = 1

var auto_simulate: bool = false
var demo_mode: bool = false
var rng := RandomNumberGenerator.new()
var navigator = NavScript.new()

var actors: Array = []
var ground_loot: Array = []
var interactables: Array[Dictionary] = []
var walls: Array = []
var acid_pools: Array = []
var decor_props: Array = []
var ground_patches: Array = []
var rings: Array = []
var telegraphs: Array = []
var tracers: Array = []
var particles_fx: Array = []
var floating_texts: Array = []
var explored: Dictionary = {}

var static_root: Node2D
var actors_root: Node2D
var hospital_gate_body: StaticBody2D = null
var _gate_rect: Rect2 = Rect2(5100, 1274, 200, 24)
var hospital_open: bool = false

var quest: Node = null
var selected_unit_id: String = "hero"
var active_party_ids: Array = []
var player_input_vector: Vector2 = Vector2.ZERO
var player_input_actor_id: String = ""
var camera_target: Vector2 = Vector2(1080, 3440)
var shake_amount: float = 0.0

var _processed_death: Dictionary = {}
var _dead_id_list: Array = []
var _standalone_quest: Node = null
var _standalone_wallet: Dictionary = {"scrap": 55}
var _standalone_stash: Node = null
var _shop_stock: Array = []
var _shop_refresh_timer: float = 360.0
var _env_timer: float = 0.0
var _explore_timer: float = 0.0
var _autosave_timer: float = 0.0
var _play_time: float = 0.0
var _game_hours: float = 8.5
var fast_travel_cd: float = 0.0
var pulse_fx_list: Array = []
var _frame_path_budget: int = 0
var _show_damage_numbers: bool = true

func _init() -> void:
	static_root = Node2D.new()
	static_root.name = "StaticBodies"
	add_child(static_root)
	actors_root = Node2D.new()
	actors_root.name = "Actors"
	add_child(actors_root)
	_ensure_layers()

func _ensure_layers() -> void:
	if get_node_or_null("Backdrop") == null:
		var b = CanvasScript.new()
		b.name = "Backdrop"
		b.mode = "backdrop"
		b.world = self
		b.z_index = -20
		add_child(b)
	if get_node_or_null("PropCanvas") == null:
		var p = CanvasScript.new()
		p.name = "PropCanvas"
		p.mode = "props"
		p.world = self
		p.z_index = -5
		add_child(p)
	# Actors sit between props and FX.
	if actors_root != null:
		actors_root.z_index = 10
	if get_node_or_null("Fx") == null:
		var fx = CanvasScript.new()
		fx.name = "Fx"
		fx.mode = "fx"
		fx.world = self
		fx.z_index = 50
		add_child(fx)

func _gs() -> Node:
	return get_node_or_null("/root/GameState")

func _quest_obj() -> Node:
	if quest != null and is_instance_valid(quest):
		return quest
	return _standalone_quest

func _ensure_quest_bound() -> void:
	_unbind_quest()
	var gs := _gs()
	if gs != null and gs.get("quest") != null:
		quest = gs.get("quest")
	else:
		if _standalone_quest == null or not is_instance_valid(_standalone_quest):
			_standalone_quest = QuestScript.new()
			_standalone_quest.name = "StandaloneQuest"
			add_child(_standalone_quest)
		quest = _standalone_quest
	quest.connect("toast_requested", Callable(self, "_on_q_toast"))
	quest.connect("victory_triggered", Callable(self, "_on_q_victory"))
	quest.connect("autosave_requested", Callable(self, "_on_q_autosave"))

func _unbind_quest() -> void:
	if quest != null and is_instance_valid(quest):
		for sig_name in ["toast_requested", "victory_triggered", "autosave_requested"]:
			if quest.is_connected(sig_name, Callable(self, "_on_q_" + ("toast" if sig_name == "toast_requested" else ("victory" if sig_name == "victory_triggered" else "autosave")))):
				pass
		# Explicit callable disconnects for exact targets.
		if quest.is_connected("toast_requested", Callable(self, "_on_q_toast")):
			quest.disconnect("toast_requested", Callable(self, "_on_q_toast"))
		if quest.is_connected("victory_triggered", Callable(self, "_on_q_victory")):
			quest.disconnect("victory_triggered", Callable(self, "_on_q_victory"))
		if quest.is_connected("autosave_requested", Callable(self, "_on_q_autosave")):
			quest.disconnect("autosave_requested", Callable(self, "_on_q_autosave"))
	quest = null

func _exit_tree() -> void:
	_unbind_quest()

func _ready() -> void:
	_ensure_layers()

func _physics_process(delta: float) -> void:
	if not auto_simulate:
		return
	var sim_dt := delta
	var gs := _gs()
	if gs != null:
		sim_dt = delta * (0.5 if demo_mode else float(gs.call("effective_speed")))
	simulate(sim_dt)

func _process(delta: float) -> void:
	# Visual-only effects run in real time and never affect gameplay state.
	_update_visual_fx(delta)
	shake_amount = maxf(0.0, shake_amount - delta * 18.0)

func build_demo_world() -> void:
	auto_simulate = true
	demo_mode = true
	build_new_game("normal", 20270101, "阿铁")
	# In demo mode remove immediate hero/enemy combat pressure while leaving a lively hub scene.
	for u in actors.duplicate():
		if str(u.get("team")) in ["bandit", "hospital"]:
			u.queue_free()
			actors.erase(u)
		elif str(u.get("persistent_id")) == "hero":
			u.set("active_party", false)
			u.set("position", Vector2(1040, 3480))
	selected_unit_id = ""
	active_party_ids = []
	camera_target = Vector2(1050, 3400)

func build_new_game(diff: String = "normal", seed_value: int = 20270101, hero_name: String = "阿铁") -> void:
	demo_mode = false
	_unbind_quest()
	_clear_world_nodes()
	_ensure_quest_bound()

	var gs := _gs()
	if gs != null and gs.has_method("reset_for_new_game"):
		gs.call("reset_for_new_game", diff, seed_value)
		if hero_name != "":
			pass
	else:
		_standalone_wallet["scrap"] = int(GameDataScript.balance.get("difficulty", {}).get(diff, {}).get("start_scrap", 55))
		if _quest_obj() != null:
			_quest_obj().call("reset")
		if _standalone_stash == null:
			_standalone_stash = InvScript.new()
			add_child(_standalone_stash)
		_standalone_stash.entries.clear()

	rng.seed = seed_value
	navigator.setup_grid(MAP_SIZE, 80.0)
	processed_reset()
	_build_static_geometry()
	_build_interactables()
	_build_props_and_ground()
	_spawn_hero_and_npcs(hero_name)
	_spawn_enemies()
	_generate_shop_stock()
	_update_explored()
	camera_target = get_hero_position()

func processed_reset() -> void:
	_processed_death.clear()
	_dead_id_list.clear()
	_play_time = 0.0
	_game_hours = 8.5
	_shop_refresh_timer = 360.0
	_env_timer = 0.0
	_autosave_timer = 0.0
	fast_travel_cd = 0.0


func _clear_world_nodes() -> void:
	for child in static_root.get_children():
		static_root.remove_child(child)
		child.free()
	for child in actors_root.get_children():
		actors_root.remove_child(child)
		child.free()
	actors.clear()
	ground_loot.clear()
	interactables.clear()
	walls.clear()
	telegraphs.clear()
	tracers.clear()
	particles_fx.clear()
	floating_texts.clear()
	rings.clear()
	explored.clear()
	hospital_gate_body = null
	hospital_open = false

func _build_static_geometry() -> void:
	# Interior cover first so cover tests and LOS logic have concrete rectangles at low indices.
	_add_wall(Rect2(760, 3210, 110, 60))
	_add_wall(Rect2(1270, 3210, 80, 60))
	# Stitching Station fence with wide east/south doorways.
	_add_wall(Rect2(700, 3150, 300, 32))
	_add_wall(Rect2(1100, 3150, 300, 32))
	_add_wall(Rect2(700, 3150, 32, 300))
	_add_wall(Rect2(700, 3660, 200, 32))
	_add_wall(Rect2(1160, 3660, 240, 32))
	_add_wall(Rect2(1400, 3150, 32, 175))
	_add_wall(Rect2(1400, 3490, 32, 202))

	# Substation ruins around power box.
	_add_wall(Rect2(2620, 2580, 260, 30))
	_add_wall(Rect2(2620, 2580, 30, 150))
	_add_wall(Rect2(2850, 2580, 30, 150))
	# Old repair shed walls.
	_add_wall(Rect2(2240, 2360, 100, 40))
	# Clinic ruins.
	_add_wall(Rect2(3260, 3550, 220, 28))
	_add_wall(Rect2(3260, 3550, 28, 190))
	_add_wall(Rect2(3452, 3550, 28, 110))

	# Bandit camp perimeter with south and west gates.
	_add_wall(Rect2(4200, 1750, 950, 36))
	_add_wall(Rect2(4200, 1750, 36, 190))
	_add_wall(Rect2(4200, 2150, 36, 220))
	_add_wall(Rect2(5114, 1750, 36, 620))
	_add_wall(Rect2(4200, 2334, 340, 36))
	_add_wall(Rect2(4780, 2334, 370, 36))
	# Camp container cover.
	_add_wall(Rect2(4330, 1880, 120, 56))
	_add_wall(Rect2(4860, 1880, 120, 56))
	_add_wall(Rect2(4330, 2160, 120, 56))
	_add_wall(Rect2(4860, 2160, 120, 56))

	# Assembly Hospital perimeter with south gate blocked by barrier.
	_add_wall(Rect2(4700, 560, 1000, 36))
	_add_wall(Rect2(4700, 560, 36, 756))
	_add_wall(Rect2(5664, 560, 36, 756))
	_add_wall(Rect2(4700, 1280, 400, 36))
	_add_wall(Rect2(5300, 1280, 400, 36))
	# Hospital cover columns away from key positions.
	_add_wall(Rect2(4850, 860, 70, 70))
	_add_wall(Rect2(5470, 860, 70, 70))
	_add_wall(Rect2(4850, 1080, 70, 70))
	_add_wall(Rect2(5470, 1080, 70, 70))

	# Extra wasteland ruins & cover blocks.
	var extra := [
		Rect2(1500, 2540, 130, 48), Rect2(1770, 2840, 110, 48), Rect2(1950, 3760, 130, 50),
		Rect2(3160, 2070, 120, 50), Rect2(3350, 3250, 120, 50), Rect2(3570, 2420, 110, 50),
		Rect2(3750, 3200, 130, 48), Rect2(2950, 3900, 130, 50), Rect2(3900, 2700, 120, 50),
		Rect2(3980, 1450, 120, 46), Rect2(4350, 1480, 110, 46),
	]
	for r in extra:
		_add_wall(r)

	# Outer map boundary walls.
	_add_wall(Rect2(-120, -120, MAP_SIZE.x + 240, 120))
	_add_wall(Rect2(-120, MAP_SIZE.y, MAP_SIZE.x + 240, 120))
	_add_wall(Rect2(-120, 0, 120, MAP_SIZE.y))
	_add_wall(Rect2(MAP_SIZE.x, 0, 120, MAP_SIZE.y))

	# Hospital gate barrier body (separate from permanent walls).
	hospital_gate_body = StaticBody2D.new()
	hospital_gate_body.name = "HospitalGateBarrier"
	hospital_gate_body.collision_layer = 1
	hospital_gate_body.collision_mask = 0
	hospital_gate_body.position = _gate_rect.get_center()
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = _gate_rect.size
	cs.shape = shape
	hospital_gate_body.add_child(cs)
	static_root.add_child(hospital_gate_body)

	navigator.set_blocked_rects(_active_block_rects())
	hospital_open = false

func _add_wall(r: Rect2) -> void:
	walls.append(r)
	var sb := StaticBody2D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.position = r.get_center()
	var cs := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = r.size
	cs.shape = shape
	sb.add_child(cs)
	static_root.add_child(sb)

func _active_block_rects() -> Array:
	var out := walls.duplicate()
	if not hospital_open:
		out.append(_gate_rect)
	return out

func set_hospital_open(open: bool) -> bool:
	if open == hospital_open:
		return true
	hospital_open = open
	if hospital_gate_body != null and is_instance_valid(hospital_gate_body):
		hospital_gate_body.collision_layer = 1 if not open else 0
		for c in hospital_gate_body.get_children():
			if c is CollisionShape2D:
				(c as CollisionShape2D).set_deferred("disabled", open)
	navigator.set_blocked_rects(_active_block_rects())
	return true

func _build_interactables() -> void:
	GameDataScript.ensure_loaded()
	var lm: Dictionary = GameDataScript.balance["landmarks"]
	interactables = [
		{"id": "terminal_main", "kind": "terminal", "pos": _lm("base_terminal"), "title": "信号终端", "used": false, "cooldown": 0.0, "radius": 40.0},
		{"id": "assembly_main", "kind": "assembly", "pos": _lm("base_assembly"), "title": "主装配台", "used": false, "cooldown": 0.0, "radius": 36.0},
		{"id": "stash_main", "kind": "stash", "pos": _lm("base_stash"), "title": "共享仓库", "used": false, "cooldown": 0.0, "radius": 34.0},
		{"id": "bed_main", "kind": "bed", "pos": _lm("base_bed"), "title": "医疗休整床", "used": false, "cooldown": 0.0, "radius": 30.0},
		{"id": "beacon_base", "kind": "beacon", "pos": _lm("beacon_base"), "title": "基地信标", "beacon_id": "base", "used": false, "cooldown": 0.0},
		{"id": "power_box", "kind": "power_box", "pos": _lm("power_box"), "title": "变电站控制箱", "used": false, "cooldown": 0.0},
		{"id": "assembly_wastes", "kind": "assembly", "pos": _lm("wastes_assembly"), "title": "旧维修棚装配台", "used": false, "cooldown": 0.0},
		{"id": "beacon_wastes", "kind": "beacon", "pos": _lm("wastes_beacon"), "title": "旷野信标", "beacon_id": "wastes", "used": false, "cooldown": 0.0},
		{"id": "beacon_camp", "kind": "beacon", "pos": _lm("camp_beacon"), "title": "赤锈信标", "beacon_id": "camp", "used": false, "cooldown": 0.0},
		{"id": "beacon_hospital", "kind": "beacon", "pos": _lm("hospital_beacon"), "title": "医院信标", "beacon_id": "hospital", "used": false, "cooldown": 0.0},
		{"id": "hospital_gate", "kind": "gate", "pos": _lm("hospital_gate"), "title": "医院南门屏障", "used": false, "cooldown": 0.0},
		{"id": "hospital_assembly", "kind": "assembly", "pos": _lm("hospital_assembly"), "title": "手术大厅装配台", "used": false, "cooldown": 0.0},
		{"id": "lingqi_firstaid", "kind": "crate", "pos": _lm("lingqi_crate"), "title": "遗落的急救箱", "used": false, "cooldown": 0.0, "items": _item_list({"med_gel": 2, "repair_kit": 1}), "scrap": 0},
		{"id": "clinic_crate", "kind": "crate", "pos": _lm("clinic_crate"), "title": "诊所冷藏箱", "used": false, "cooldown": 0.0, "items": _item_list({"surgical_case": 1, "med_gel": 2}), "scrap": 15},
	]

	var crate_positions := [
		Vector2(1520, 2660), Vector2(1760, 2960), Vector2(2050, 3720), Vector2(2360, 2600),
		Vector2(2920, 2780), Vector2(3160, 2290), Vector2(3420, 3360), Vector2(3620, 2540),
		Vector2(3030, 3990), Vector2(3990, 2730), Vector2(4050, 1580), Vector2(4410, 1600),
		Vector2(4520, 1880), Vector2(4980, 2090), Vector2(4890, 730), Vector2(5480, 730),
	]
	for i in range(crate_positions.size()):
		var p := _place_open(crate_positions[i])
		var loot_rng := RandomNumberGenerator.new()
		loot_rng.seed = rng.seed + i * 97 + 31
		var tier := 1 if i < 10 else 2
		var tdef: Dictionary = GameDataScript.loot["loot_by_tier"][str(tier)]
		var scrap := loot_rng.randi_range(int(tdef["scrap"][0]), int(tdef["scrap"][1])) + 12
		interactables.append({
			"id": "crate_%02d" % i,
			"kind": "crate",
			"pos": p,
			"title": "补给箱",
			"used": false,
			"cooldown": 0.0,
			"items": _random_supply_items(loot_rng),
			"scrap": scrap,
		})

	var salvage_positions := [
		Vector2(1400, 2920), Vector2(1880, 2480), Vector2(2250, 3260), Vector2(2640, 3450),
		Vector2(3060, 3020), Vector2(3460, 2860), Vector2(3720, 3680), Vector2(3960, 2260),
		Vector2(4400, 1520), Vector2(4940, 1520),
	]
	for i in range(salvage_positions.size()):
		interactables.append({
			"id": "salvage_%02d" % i,
			"kind": "salvage",
			"pos": _place_open(salvage_positions[i]),
			"title": "废铁堆",
			"used": false,
			"cooldown": 0.0,
		})

	acid_pools = [Rect2(1580, 2640, 210, 110), Rect2(3060, 3000, 230, 130), Rect2(3550, 2500, 200, 115)]

func _item_list(dict_items: Dictionary) -> Array:
	var out: Array = []
	for id in dict_items:
		var cnt := int(dict_items[id])
		if GameDataScript.item_kind(str(id)) in ["part", "weapon"]:
			for _n in range(cnt):
				var e := GameDataScript.make_item_entry(str(id))
				if not e.is_empty():
					out.append(e)
		else:
			var e2 := GameDataScript.make_item_entry(str(id), cnt)
			if not e2.is_empty():
				out.append(e2)
	return out

func _random_supply_items(r: RandomNumberGenerator) -> Array:
	var arr: Array = []
	arr.append(GameDataScript.make_item_entry("ammo", r.randi_range(16, 36)))
	if r.randf() < 0.8:
		arr.append(GameDataScript.make_item_entry("med_gel", r.randi_range(1, 2)))
	if r.randf() < 0.6:
		arr.append(GameDataScript.make_item_entry("repair_kit", 1))
	if r.randf() < 0.5:
		arr.append(GameDataScript.make_item_entry("ration", r.randi_range(1, 2)))
	if r.randf() < 0.32:
		var parts_pool: Array = ["part_agile_left_arm", "part_agile_right_arm", "part_agile_left_leg", "part_agile_right_leg", "part_scrap_head", "part_scrap_core"]
		arr.append(GameDataScript.make_item_entry(str(parts_pool[r.randi_range(0, parts_pool.size() - 1)]), 1, -1.0))
	return arr

func _build_props_and_ground() -> void:
	ground_patches.clear()
	decor_props.clear()
	var r := RandomNumberGenerator.new()
	r.seed = int(rng.seed) + 777
	for i in range(240):
		var pos := Vector2(r.randf_range(60, MAP_SIZE.x - 60), r.randf_range(60, MAP_SIZE.y - 60))
		ground_patches.append({"pos": pos, "r": r.randf_range(28, 110), "c": Color(0.26, 0.22, 0.17, r.randf_range(0.12, 0.28))})
	for i in range(150):
		var pos2 := Vector2(r.randf_range(120, MAP_SIZE.x - 120), r.randf_range(120, MAP_SIZE.y - 120))
		if _point_in_wall(pos2) or pos2.distance_to(Vector2(1050, 3400)) < 420:
			continue
		var prefix := "env" if i % 3 != 0 else "structure"
		var max_n := 20 if prefix == "env" else 16
		var key := "%s_%02d" % [prefix, r.randi_range(1, max_n)]
		decor_props.append({"pos": pos2, "tex": key, "size": r.randf_range(32, 58), "alpha": r.randf_range(0.55, 0.9)})
	# Extra terminals/generators beside landmarks.
	decor_props.append({"pos": Vector2(1095, 3400), "tex": "structure_05", "size": 58.0})
	decor_props.append({"pos": Vector2(2750, 2665), "tex": "structure_11", "size": 64.0})
	decor_props.append({"pos": Vector2(5200, 730), "tex": "structure_14", "size": 70.0})

func _lm(key: String) -> Vector2:
	var a: Array = GameDataScript.balance.get("landmarks", {}).get(key, [1050, 3400])
	return Vector2(float(a[0]), float(a[1]))

func _place_open(preferred: Vector2) -> Vector2:
	if not _point_in_wall(preferred):
		return preferred
	for radius in range(20, 420, 20):
		for i in range(12):
			var a := TAU * float(i) / 12.0
			var p := preferred + Vector2(cos(a), sin(a)) * float(radius)
			if is_point_walkable(p):
				return p
	return Vector2(clampf(preferred.x, 100, MAP_SIZE.x - 100), clampf(preferred.y, 100, MAP_SIZE.y - 100))

func is_point_walkable(pos: Vector2) -> bool:
	if pos.x < 24.0 or pos.y < 24.0 or pos.x > MAP_SIZE.x - 24.0 or pos.y > MAP_SIZE.y - 24.0:
		return false
	return not _point_in_wall(pos)

func _point_in_wall(pos: Vector2) -> bool:
	for r in walls:
		if (r as Rect2).grow(-3.0).has_point(pos):
			return true
	if not hospital_open and _gate_rect.grow(-2.0).has_point(pos):
		return true
	return false

func has_line_of_sight(from_pos: Vector2, to_pos: Vector2) -> bool:
	for r in _active_block_rects():
		var rect: Rect2 = r
		if rect.grow(-2.0).has_point(from_pos) and rect.grow(-2.0).has_point(to_pos):
			continue
		if _segment_crosses_rect(from_pos, to_pos, rect):
			return false
	return true

func _segment_crosses_rect(a: Vector2, b: Vector2, r: Rect2) -> bool:
	var p0 := r.position
	var p1 := Vector2(r.end.x, r.position.y)
	var p2 := r.end
	var p3 := Vector2(r.position.x, r.end.y)
	for pair in [[p0, p1], [p1, p2], [p2, p3], [p3, p0]]:
		var hit = Geometry2D.segment_intersects_segment(a, b, pair[0], pair[1])
		if hit != null:
			return true
	return false

func in_safe_zone(pos: Vector2) -> bool:
	return pos.distance_to(_lm("base_terminal")) <= float(GameDataScript.balance.get("safe_zone_radius", 620.0))

func spawn_actor(arch_id: String, pos: Vector2, options: Dictionary = {}) -> Variant:
	var u = ActorScript.new()
	var pid := str(options.get("persistent_id", "%s_%d" % [arch_id, actors.size() + 1]))
	var clean_pos := _place_open(pos)
	options["pos"] = clean_pos
	u.call("setup_from_archetype", arch_id, pid, options)
	actors_root.add_child(u)
	actors.append(u)
	u.body.connect("actor_died", Callable(self, "_on_actor_died").bind(u))
	u.body.connect("part_detached", Callable(self, "_on_part_detached").bind(u))
	return u

func _spawn_hero_and_npcs(hero_name: String) -> void:
	var hero = spawn_actor("hero", _lm("hero_spawn"), {"persistent_id": "hero", "name": hero_name, "team": "squad", "recruited": true, "active_party": true})
	hero.set("bench_index", 1)
	selected_unit_id = "hero"
	active_party_ids = ["hero"]

	var alan = spawn_actor("companion_alan", _lm("recruit_alan"), {"persistent_id": "recruit_alan", "team": "civilian"})
	alan.set("hold_position", true)
	var anvil = spawn_actor("companion_anvil", _lm("recruit_anvil"), {"persistent_id": "recruit_anvil", "team": "civilian"})
	anvil.set("hold_position", true)

	var merchant = spawn_actor("merchant", _lm("merchant"), {"persistent_id": "npc_merchant", "team": "civilian"})
	merchant.set("hold_position", true)
	var doctor = spawn_actor("doctor", _lm("doctor"), {"persistent_id": "npc_doctor", "team": "civilian"})
	doctor.set("hold_position", true)

	var lingqi = spawn_actor("companion_lingqi", _lm("lingqi_pos"), {"persistent_id": "npc_lingqi", "team": "civilian"})
	lingqi.body.get_part("torso")["hp"] = 0.0
	lingqi.body.get_part("left_leg")["hp"] = 0.0
	lingqi.body.call("_emit_downed_transition")

func _spawn_enemies() -> void:
	# Named early gunner used by tests and nearby tutorial combat.
	spawn_actor("gunner", Vector2(1680, 2620), {"persistent_id": "wastes_gunner_1"})
	spawn_actor("scavenger", Vector2(1620, 2720), {"persistent_id": "wastes_scav_1"})
	spawn_actor("knifer", Vector2(1730, 2800), {"persistent_id": "wastes_knifer_1"})

	var groups := [
		{"c": Vector2(2020, 3820), "ids": ["scavenger", "knifer", "gunner"]},
		{"c": Vector2(3240, 2120), "ids": ["scavenger", "gunner", "hunter"]},
		{"c": Vector2(3460, 3320), "ids": ["knifer", "knifer", "gunner"]},
		{"c": Vector2(1520, 2300), "ids": ["scavenger", "scavenger", "hunter"]},
	]
	var idx := 0
	for g in groups:
		var center: Vector2 = g["c"]
		var ids: Array = g["ids"]
		for j in range(ids.size()):
			var angle := TAU * float(j) / float(ids.size()) + 0.4
			idx += 1
			var p := _place_open(center + Vector2(cos(angle), sin(angle)) * 120.0)
			spawn_actor(str(ids[j]), p, {"persistent_id": "camp_group_%02d_%s" % [idx, str(ids[j])]})

	# Substation guards around (but clear of) power box.
	spawn_actor("scavenger", Vector2(2560, 2760), {"persistent_id": "sub_scav_1"})
	spawn_actor("gunner", Vector2(2920, 2770), {"persistent_id": "sub_gunner_1"})
	spawn_actor("brute", Vector2(2760, 2470), {"persistent_id": "sub_brute_1"})

	# Bandit camp defenders.
	var camp_spawns := [
		["gunner", Vector2(4490, 2450)], ["knifer", Vector2(4810, 2460)],
		["gunner", Vector2(4310, 1815)], ["knifer", Vector2(4450, 1940)], ["gunner", Vector2(4930, 1820)],
		["hunter", Vector2(5010, 1990)], ["knifer", Vector2(4350, 2210)], ["gunner", Vector2(4950, 2210)],
		["brute", Vector2(4515, 2090)], ["hunter", Vector2(4800, 2110)],
	]
	for i in range(camp_spawns.size()):
		spawn_actor(str(camp_spawns[i][0]), camp_spawns[i][1], {"persistent_id": "redrust_%02d" % i})
	spawn_actor("captain", _lm("captain_pos"), {"persistent_id": "boss_captain"})

	# Hospital guards.
	var hosp_spawns := [
		["enforcer", Vector2(5010, 1410)], ["gunner", Vector2(5290, 1420)],
		["surgeon", Vector2(4910, 1020)], ["surgeon", Vector2(5490, 1020)],
		["enforcer", Vector2(4880, 680)], ["enforcer", Vector2(5520, 680)],
		["gunner", Vector2(5050, 740)], ["hunter", Vector2(5350, 740)],
		["surgeon", Vector2(5000, 1160)], ["enforcer", Vector2(5410, 1160)],
	]
	for i in range(hosp_spawns.size()):
		spawn_actor(str(hosp_spawns[i][0]), hosp_spawns[i][1], {"persistent_id": "hospital_unit_%02d" % i})
	spawn_actor("boss", _lm("boss_pos"), {"persistent_id": "boss_hefei"})

func find_actor_by_id(pid: String) -> Variant:
	for u in actors:
		if u != null and is_instance_valid(u) and str(u.get("persistent_id")) == pid:
			return u
	return null

func get_selected_actor() -> Variant:
	var u: Variant = find_actor_by_id(selected_unit_id)
	if u != null and not u.call("is_dead") and bool(u.get("active_party")):
		return u
	for id in active_party_ids:
		var cand: Variant = find_actor_by_id(str(id))
		if cand != null and not cand.call("is_dead"):
			selected_unit_id = str(cand.get("persistent_id"))
			return cand
	return null

func get_hero_position() -> Vector2:
	var h: Variant = get_selected_actor()
	if h != null:
		return h.get("position")
	return _lm("hero_spawn")

func active_party_units() -> Array:
	var out: Array = []
	for id in active_party_ids:
		var u: Variant = find_actor_by_id(str(id))
		if u != null and bool(u.get("active_party")):
			out.append(u)
	return out

func party_invs() -> Array:
	var out: Array = []
	for u in actors:
		if u != null and is_instance_valid(u) and str(u.get("team")) == "squad" and bool(u.get("recruited")) and not u.call("is_dead"):
			out.append(u.get("inventory"))
	return out

func party_item_count(id: String) -> int:
	var c := 0
	for inv in party_invs():
		c += int(inv.count_id(id))
	return c

func get_wallet() -> int:
	var gs := _gs()
	if gs != null:
		return int(gs.get("wallet_scrap"))
	return int(_standalone_wallet.get("scrap", 0))

func _change_wallet(delta: int) -> void:
	var gs := _gs()
	if gs != null:
		gs.call("add_scrap", delta)
	else:
		_standalone_wallet["scrap"] = maxi(0, int(_standalone_wallet["scrap"]) + delta)

func enemy_sight_mult_for(u: Variant) -> float:
	if str(u.get("team")) == "squad":
		return 1.0
	var gs := _gs()
	if gs != null:
		return float(gs.call("difficulty_sight_mult"))
	return 1.0

func difficulty_damage_for_attacker(u: Variant) -> float:
	if str(u.get("team")) == "squad":
		return 1.0
	var gs := _gs()
	if gs != null:
		return float(gs.call("difficulty_enemy_damage_mult"))
	return 1.0

func is_hostile(a: Variant, b: Variant) -> bool:
	if a == null or b == null or a == b:
		return false
	if a.call("is_dead") or b.call("is_dead"):
		return false
	if str(a.get("role")) in ["merchant", "doctor"] or str(b.get("role")) in ["merchant", "doctor"]:
		return false
	var ta := str(a.get("team"))
	var tb := str(b.get("team"))
	if ta == "squad" and tb in ["bandit", "hospital"]:
		return true
	if tb == "squad" and ta in ["bandit", "hospital"]:
		return true
	return false

func compute_path_for(u: Variant, goal: Vector2, priority: bool) -> PackedVector2Array:
	_frame_path_budget += 1
	if not priority and _frame_path_budget > 10:
		return PackedVector2Array()
	return navigator.find_path(u.get("position"), goal)

func command_move(u: Variant, dest: Vector2, append_waypoint: bool = false) -> void:
	if u == null or u.call("is_dead") or u.call("is_downed"):
		return
	var clean_dest := _place_open(dest)
	if append_waypoint and bool(u.get("has_move_order")):
		(u.get("queued_waypoints") as Array).append(clean_dest)
		return
	u.set("move_target", clean_dest)
	u.set("has_move_order", true)
	u.set("order_attack_target", null)
	u.set("path_points", navigator.find_path(u.get("position"), clean_dest))
	u.set("path_index", 0)
	u.set("path_goal", clean_dest)
	u.set("repath_timer", 0.6)
	emit_signal("order_changed")

func command_attack(u: Variant, target: Variant) -> void:
	if u == null or target == null or u.call("is_dead") or u.call("is_downed"):
		return
	u.set("order_attack_target", target)
	u.set("has_move_order", false)
	u.set("path_points", PackedVector2Array())
	u.set("preferred_slot", str(u.get("preferred_slot")) if str(u.get("preferred_slot")) != "" else "auto")
	u.set("state_time", 0.0)

func try_attack(attacker: Variant, target: Variant) -> Dictionary:
	if attacker == null or target == null or not is_instance_valid(attacker) or not is_instance_valid(target):
		return {"ok": false, "reason": "无效目标"}
	if attacker.call("is_dead") or attacker.call("is_downed"):
		return {"ok": false, "reason": "攻击者倒地或死亡"}
	if target.call("is_dead"):
		return {"ok": false, "reason": "目标已死亡"}
	if not is_hostile(attacker, target) and not (attacker.get("team") == "squad" and target.get("team") in ["bandit", "hospital"]):
		return {"ok": false, "reason": "不能攻击非敌对角色"}
	if float(attacker.get("attack_cooldown")) > 0.0:
		return {"ok": false, "reason": "攻击冷却中"}
	if float(attacker.get("stun_timer")) > 0.0:
		return {"ok": false, "reason": "短路硬直"}
	if float(attacker.get("reload_timer")) > 0.0:
		return {"ok": false, "reason": "换弹中"}

	var w0: Dictionary = attacker.combat_weapon()
	var der: Dictionary = attacker.derive_now()
	var dist := (attacker.get("position") as Vector2).distance_to(target.get("position"))
	var w_preview := w0
	var will_fallback := false
	if str(w0.get("category", "melee")) == "ranged" and not bool(w0.get("infinite_ammo", false)) and int(attacker.get("ammo_loaded")) <= 0:
		if int(attacker.inventory.count_id("ammo")) > 0:
			attacker.call("start_reload")
			return {"ok": false, "reason": "开始换弹", "reload_started": true}
		w_preview = GameDataScript.weapon_def("fists")
		will_fallback = true

	var eff_range := CombatScript.effective_max_range(w_preview, der)
	if dist > eff_range + (10.0 if str(w_preview.get("category")) == "melee" else 0.0):
		return {"ok": false, "reason": "超出射程", "out_of_range": true}
	if not has_line_of_sight(attacker.get("position"), target.get("position")):
		return {"ok": false, "reason": "视线被掩体阻挡", "blocked_los": true}

	var pre: Dictionary = attacker.call("prepare_shot")
	if not bool(pre.get("can_fire", false)):
		return {"ok": false, "reason": str(pre.get("reason", "无法开火")), "reload_started": bool(pre.get("reload_started", false))}
	var w: Dictionary = pre["weapon"]
	if bool(pre.get("use_fallback_melee", false)):
		will_fallback = true

	var der_after: Dictionary = attacker.derive_now()
	var pellets := maxi(1, int(w.get("pellets", 1)))
	var total_dmg := 0
	var hits := 0
	var last_msg := ""
	for p_i in range(pellets):
		if target.call("is_dead"):
			break
		var res: Dictionary = CombatScript.resolve_bodies(attacker, der_after, str(attacker.get("team")), difficulty_damage_for_attacker(attacker), target.body, target.derive_now(), w, str(attacker.get("preferred_slot")) if not will_fallback else "auto", rng, dist)
		if bool(res.get("hit", false)):
			hits += 1
			total_dmg += int(res.get("damage", 0))
			last_msg = str(res.get("message", ""))
			_spawn_hit_fx(target, res, w)
			if bool(res.get("short_circuit", false)):
				target.set("stun_timer", maxf(float(target.get("stun_timer")), 0.22 if str(target.get("archetype_id")) == "boss" else 0.45))
		elif str(res.get("reason", "")) != "" and p_i == 0:
			last_msg = str(res.get("reason"))

	# Apply cooldown and visual/sound feedback.
	var cd := CombatScript.attack_cooldown(w, der_after)
	attacker.set("attack_cooldown", cd)
	attacker.set("aim_angle", ((target.get("position") as Vector2) - (attacker.get("position") as Vector2)).angle())
	attacker.set("muzzle_flash", 0.1)
	if str(w.get("category", "melee")) == "ranged":
		var col := Color(1.0, 0.72, 0.30)
		if str(w.get("kind", "kinetic")) == "shock":
			col = Color(0.35, 0.92, 1.0)
		tracers.append({"from": (attacker.get("position") as Vector2) + Vector2(0, -8), "to": (target.get("position") as Vector2) + Vector2(rng.randf_range(-10, 10), rng.randf_range(-14, 6)), "color": col, "ttl": 0.09, "max_ttl": 0.09, "width": 2.6})
		_play_sfx(_shot_sound(str(w.get("id", ""))), attacker.get("position"))
		emit_noise(attacker.get("position"), 620.0, str(attacker.get("team")))
		if str(attacker.get("team")) == "squad" and bool(attacker.get("stealth")):
			attacker.set("stealth", false)
	else:
		_play_sfx("melee_swing", attacker.get("position"))
		tracers.append({"from": (attacker.get("position") as Vector2) + Vector2(-18, -12), "to": (target.get("position") as Vector2) + Vector2(14, 8), "color": Color(1, 0.92, 0.75), "ttl": 0.1, "max_ttl": 0.1, "width": 3.5})


	if will_fallback and str(attacker.get("team")) == "squad":
		_add_float_text((attacker.get("position") as Vector2) + Vector2(0, -42), "弹药耗尽·枪托", Color(1.0, 0.76, 0.30), 12)
	return {"ok": true, "damage": total_dmg, "hits": hits, "killed": target.call("is_dead"), "message": last_msg, "weapon_id": str(w.get("id", ""))}

func _shot_sound(wid: String) -> String:
	match wid:
		"pistol", "smg":
			return "shoot_pistol"
		"shotgun":
			return "shoot_shotgun"
		"arc_gun":
			return "shoot_shock"
		_:
			return "shoot_rifle"

func _play_sfx(key: String, pos: Vector2, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and audio.has_method("play_sfx"):
		audio.call("play_sfx", key, pos, volume_db, pitch)

func _spawn_hit_fx(target: Variant, res: Dictionary, w: Dictionary) -> void:
	var p: Vector2 = target.get("position")
	target.set("hit_flash", 0.16)
	var slot := str(res.get("slot", "torso"))
	var mat := str(target.body.slot_info(slot).get("material", "flesh")) if not target.body.is_empty(slot) else "metal"
	var spark_col := Color(1.0, 0.82, 0.32) if mat != "flesh" else Color(0.85, 0.20, 0.22)
	if str(w.get("kind", "")) == "shock":
		spark_col = Color(0.42, 0.92, 1.0)
	for i in range(7):
		particles_fx.append({"pos": p + Vector2(0, -10), "vel": Vector2(rng.randf_range(-90, 90), rng.randf_range(-110, 50)), "color": spark_col, "ttl": rng.randf_range(0.25, 0.55), "max_ttl": 0.55, "size": rng.randf_range(2.0, 4.5)})
	var text := "-%d %s" % [int(res.get("damage", 0)), str(GameDataScript.SLOT_NAMES.get(slot, slot))]
	if bool(res.get("crit", false)):
		text = "暴击!" + text
	_add_float_text(p + Vector2(rng.randf_range(-16, 16), -36), text, Color(1.0, 0.88, 0.36) if bool(res.get("crit", false)) else Color(1.0, 0.62, 0.48), 16 if bool(res.get("crit", false)) else 14, "damage")
	if str(target.get("team")) == "squad":
		emit_signal("squad_hit")
	if str(target.get("team")) == "squad" and shake_amount < 6.0:
		shake_amount = minf(7.0, shake_amount + 2.2)
	_play_sfx("hit_metal" if mat != "flesh" else "hit_flesh", p, -4.0)

func _add_float_text(pos: Vector2, text: String, color: Color, size: int = 14, kind: String = "info") -> void:
	if floating_texts.size() > 80:
		floating_texts.pop_front()
	floating_texts.append({"pos": pos, "text": text, "color": color, "ttl": 1.05, "max_ttl": 1.05, "size": size, "kind": kind})

func _on_part_detached(_slot: String, detached_part: Dictionary, unit: Variant) -> void:
	if unit == null or detached_part.is_empty():
		return
	_drop_detached_part(unit, detached_part)

func _drop_detached_part(target: Variant, dp: Dictionary) -> void:
	var item := GameDataScript.make_item_entry(str(dp["id"]), 1, float(dp["hp"]))
	var part_name := GameDataScript.item_name(str(dp["id"]))
	ground_loot.append({
		"id": "loot_sever_%d" % (Time.get_ticks_msec() + rng.randi_range(0, 9999)),
		"pos": (target.get("position") as Vector2) + Vector2(rng.randf_range(-18, 18), rng.randf_range(-18, 18)),
		"items": [item],
		"part_slots": {str(item["uid"]): str(GameDataScript.part_def(str(dp["id"]))["slot"])},
		"scrap": 0,
		"label": "断落部件：" + part_name,
		"ttl": 180.0,
		"source_actor_id": str(target.get("persistent_id")),
	})
	quest.stats["limbs_detached"] = int(quest.stats.get("limbs_detached", 0)) + 1
	_add_float_text((target.get("position") as Vector2) + Vector2(0, -64), part_name + "断落！", Color(1.0, 0.32, 0.30), 17, "info")
	emit_signal("toast_requested", part_name + "被打断掉落！可在原地拾回修理后重新安装。", Color(1.0, 0.58, 0.32))

func emit_noise(pos: Vector2, radius: float, source_team: String) -> void:
	if source_team != "squad":
		return
	for u in actors:
		if u == null or not is_instance_valid(u) or u.call("is_dead") or str(u.get("team")) not in ["bandit", "hospital"]:
			continue
		var d: float = (u.get("position") as Vector2).distance_to(pos)
		if d <= radius:
			u.set("heard_pos", pos)
			u.set("has_heard_pos", true)
			u.set("alert_timer", 7.0)

func _on_actor_died(u: Variant) -> void:
	if u == null or _processed_death.has(str(u.get("persistent_id"))):
		return
	_processed_death[str(u.get("persistent_id"))] = true
	_dead_id_list.append(str(u.get("persistent_id")))
	u.set("ai_state", "dead")
	u.set("has_move_order", false)
	u.set("order_attack_target", null)
	u.set("desired_velocity", Vector2.ZERO)
	u.set("collision_layer", 0)
	u.set("collision_mask", 0)
	if u.get("carried_by") != null and is_instance_valid(u.get("carried_by")):
		u.get("carried_by").set("carried_actor", null)
		u.set("carried_by", null)

	if str(u.get("team")) in ["bandit", "hospital"] and str(u.get("role")) not in ["merchant", "doctor"]:
		var arch := GameDataScript.archetype(str(u.get("archetype_id")))
		var res: Dictionary = quest.call("on_enemy_killed", arch, str(u.get("persistent_id")), party_invs())
		if int(res.get("xp", 0)) > 0:
			grant_squad_xp(int(res["xp"]))
		_create_corpse_loot(u)
	elif str(u.get("team")) == "squad":
		emit_signal("toast_requested", str(u.get("display_name")) + "的芯核熄灭了……普通治疗无法复活。", Color(1.0, 0.35, 0.35))
		_check_all_squad_dead()
	_play_sfx("explosion" if str(u.get("archetype_id")) in ["boss", "captain"] else "hit_metal", u.get("position"))

func _create_corpse_loot(u: Variant) -> void:
	var arch := GameDataScript.archetype(str(u.get("archetype_id")))
	var tier_key := str(int(arch.get("loot_tier", 1)))
	var tdef: Dictionary = GameDataScript.loot["loot_by_tier"].get(tier_key, GameDataScript.loot["loot_by_tier"]["1"])
	var items: Array = []
	var wid := str(u.current_weapon().get("id", "fists"))
	if wid != "fists" and wid != "boss_cannon":
		items.append(GameDataScript.make_item_entry(wid))
	if GameDataScript.loot["loot_by_tier"].has(tier_key):
		var ammo_n := rng.randi_range(int(tdef["ammo"][0]), int(tdef["ammo"][1]))
		if ammo_n > 0 and wid != "wrench" and wid != "machete" and wid != "heavy_hammer":
			items.append(GameDataScript.make_item_entry("ammo", ammo_n))
		if rng.randf() < float(tdef.get("gel_chance", 0.4)):
			items.append(GameDataScript.make_item_entry("med_gel", 1))
		if rng.randf() < float(tdef.get("kit_chance", 0.3)):
			items.append(GameDataScript.make_item_entry("repair_kit", 1))
		if rng.randf() < float(tdef.get("ration_chance", 0.3)):
			items.append(GameDataScript.make_item_entry("ration", 1))

	# Detachable body parts keep the exact remaining HP at death.
	var candidates: Array = []
	for s in GameDataScript.SLOTS:
		if s == "core" or u.body.is_empty(s) or float(u.body.get_part(s)["hp"]) <= 0.0:
			continue
		candidates.append({"slot": s, "id": str(u.body.get_part(s)["id"]), "hp": float(u.body.get_part(s)["hp"])})
	# Shuffle deterministically using world rng.
	for i in range(candidates.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = candidates[i]
		candidates[i] = candidates[j]
		candidates[j] = tmp
	var min_p := int(tdef.get("parts_count", [1, 2])[0])
	var max_p := int(tdef.get("parts_count", [1, 2])[1])
	var take_n := mini(candidates.size(), rng.randi_range(min_p, maxi(min_p, max_p)))
	if str(u.get("archetype_id")) == "captain" or str(u.get("archetype_id")) == "boss":
		take_n = mini(candidates.size(), maxi(2, take_n))
	var part_slots := {}
	for i in range(take_n):
		var c: Dictionary = candidates[i]
		var entry := GameDataScript.make_item_entry(str(c["id"]), 1, float(c["hp"]))
		items.append(entry)
		part_slots[str(entry["uid"])] = str(c["slot"])

	# Bonus prototype drops for bosses and experimental bosses.
	if str(u.get("archetype_id")) == "boss":
		var used_slots := {}
		var protos := ["part_proto_right_arm", "part_proto_left_leg", "part_proto_head", "part_proto_torso"]
		var added := 0
		for pid in protos:
			if added >= 2:
				break
			var ps := str(GameDataScript.part_def(pid)["slot"])
			if used_slots.has(ps):
				continue
			used_slots[ps] = true
			items.append(GameDataScript.make_item_entry(pid, 1, -1.0))
			added += 1
	elif str(u.get("archetype_id")) == "captain":
		items.append(GameDataScript.make_item_entry("part_agile_right_arm", 1, -1.0))

	var scrap := rng.randi_range(int(tdef["scrap"][0]), int(tdef["scrap"][1]))
	ground_loot.append({
		"id": "loot_" + str(u.get("persistent_id")),
		"pos": u.get("position"),
		"items": items,
		"part_slots": part_slots,
		"scrap": scrap,
		"label": str(u.get("display_name")) + "的遗物",
		"ttl": 180.0,
		"source_actor_id": str(u.get("persistent_id")),
	})

func grant_squad_xp(amount: int) -> void:
	if amount <= 0:
		return
	for u in active_party_units():
		if u == null or u.call("is_dead"):
			continue
		var ups: int = int(u.stats.call("gain_xp", amount))
		if ups > 0:
			_play_sfx("level_up", u.get("position"))
			emit_signal("toast_requested", str(u.get("display_name")) + "升到了 Lv.%d（+%d 属性点）" % [int(u.stats.get("level")), ups * 2], Color(0.45, 0.95, 0.70))

func simulate(sim_dt: float) -> void:
	if sim_dt <= 0.0 or quest == null:
		return
	_frame_path_budget = 0
	_play_time += sim_dt
	_game_hours += sim_dt / 15.0
	if _game_hours >= 24.0:
		_game_hours -= 24.0
	fast_travel_cd = maxf(0.0, fast_travel_cd - sim_dt)

	# Containers & loot timers.
	for obj in interactables:
		if float(obj.get("cooldown", 0.0)) > 0.0:
			obj["cooldown"] = maxf(0.0, float(obj["cooldown"]) - sim_dt)
	for i in range(ground_loot.size() - 1, -1, -1):
		ground_loot[i]["ttl"] = float(ground_loot[i]["ttl"]) - sim_dt
		if float(ground_loot[i]["ttl"]) <= 0.0:
			ground_loot.remove_at(i)
	_shop_refresh_timer -= sim_dt
	if _shop_refresh_timer <= 0.0:
		_generate_shop_stock()
		_shop_refresh_timer = 360.0

	# Body status ticks for every non-dead actor (including carried wounded).
	for u in actors.duplicate():
		if u == null or not is_instance_valid(u):
			actors.erase(u)
			continue
		if not u.call("is_dead"):
			u.body.call("tick", sim_dt)
			u.call("tick_combat_timers", sim_dt)

	# Player direct WASD vector on selected actor.
	var input_actor: Variant = null
	if player_input_actor_id != "" and player_input_vector.length_squared() > 0.01:
		input_actor = find_actor_by_id(player_input_actor_id)
		if input_actor != null and (not bool(input_actor.get("active_party")) or input_actor.call("is_downed") or input_actor.call("is_dead")):
			input_actor = null

	# AI decisions and movement integration.
	for u in actors.duplicate():
		if u == null or not is_instance_valid(u):
			continue
		if u.call("is_dead"):
			continue
		if u.get("carried_by") != null:
			u.set("desired_velocity", Vector2.ZERO)
			continue
		if demo_mode:
			_demo_step(u, sim_dt)
		else:
			AIScript.step(u, self, sim_dt)
		if u == input_actor:
			# Direct WASD overrides path and auto movement, still allows opportunistic shooting via AI earlier.
			u.set("has_move_order", false)
			var mv := player_input_vector.normalized()
			u.set("desired_velocity", mv * float(u.derive_now().get("move_speed", 150.0)))
			u.set("aim_angle", mv.angle() if mv.length_squared() > 0.01 else float(u.get("aim_angle")))
		_integrate_actor(u, sim_dt)
		_tick_special_npc(u, sim_dt)
		if u.get("carried_actor") != null:
			u.call("sync_carried_position")

	player_input_vector = Vector2.ZERO
	player_input_actor_id = ""
	_separate_units(sim_dt)

	# Telegraph AoEs detonate after movement (players can dodge during warning).
	for i in range(telegraphs.size() - 1, -1, -1):
		telegraphs[i]["remaining"] = float(telegraphs[i]["remaining"]) - sim_dt
		if float(telegraphs[i]["remaining"]) <= 0.0:
			_detonate_telegraph(telegraphs[i])
			telegraphs.remove_at(i)

	# Acid environment tick twice per second.
	_env_timer += sim_dt
	if _env_timer >= 0.5:
		var step_t := _env_timer
		_env_timer = 0.0
		_apply_acid(step_t)

	_explore_timer += sim_dt
	if _explore_timer >= 0.5:
		_explore_timer = 0.0
		_update_explored()

	_autosave_timer += sim_dt
	if _autosave_timer >= 90.0:
		_autosave_timer = 0.0
		if not in_combat_near_squad():
			emit_signal("autosave_requested")

func _demo_step(u: Variant, dt: float) -> void:
	# Title background NPCs gently stroll around their home stations.
	var home: Vector2 = u.get("home_pos")
	var t := Time.get_ticks_msec() * 0.0004 + float(absi(str(u.get("persistent_id")).hash()) % 100)
	var target := home + Vector2(cos(t) * 36.0, sin(t * 1.3) * 28.0)
	if u.get("position").distance_to(target) > 8.0:
		u.set("desired_velocity", (target - u.get("position")).normalized() * 32.0)
		u.set("aim_angle", (target - u.get("position")).angle())
	else:
		u.set("desired_velocity", Vector2.ZERO)

func _integrate_actor(u: Variant, dt: float) -> void:
	if dt <= 0.0 or u.get("carried_by") != null:
		return
	if u.call("is_dead") or u.call("is_downed") or float(u.get("stun_timer")) > 0.0:
		return
	var dv: Vector2 = u.get("desired_velocity")
	if bool(u.get("has_move_order")) and (u.get("position") as Vector2).distance_to(u.get("move_target")) < 22.0:
		var q: Array = u.get("queued_waypoints")
		if not q.is_empty():
			var next_goal: Vector2 = q.pop_front()
			command_move(u, next_goal, false)
		else:
			u.set("has_move_order", false)
			u.set("path_points", PackedVector2Array())
			u.set("desired_velocity", Vector2.ZERO)
			dv = Vector2.ZERO

	var motion := dv * dt
	u.set("velocity", dv)
	if motion.length_squared() > 0.0001:
		_move_with_slide(u, motion)
		u.set("walk_phase", float(u.get("walk_phase")) + motion.length() * 0.16)
		if str(u.get("ai_state")) not in ["attack"]:
			u.set("aim_angle", motion.angle())

func _move_with_slide(u: Variant, motion: Vector2) -> void:
	if u.get("carried_by") != null:
		return
	var col: KinematicCollision2D = u.move_and_collide(motion, false, 0.08, true)
	if col != null:
		var n := col.get_normal()
		var slide_motion := motion.slide(n) * 0.86
		if slide_motion.length_squared() > 0.001:
			u.move_and_collide(slide_motion, false, 0.08, true)

func _separate_units(_dt: float) -> void:
	var n := actors.size()
	for i in range(n):
		var a = actors[i]
		if a == null or not is_instance_valid(a) or a.call("is_dead") or a.get("carried_by") != null:
			continue
		for j in range(i + 1, n):
			var b = actors[j]
			if b == null or not is_instance_valid(b) or b.call("is_dead") or b.get("carried_by") != null:
				continue
			var d: Vector2 = (a.get("position") as Vector2) - (b.get("position") as Vector2)
			var dist := d.length()
			if dist < 28.0 and dist > 0.01:
				var push := d / dist * (28.0 - dist) * 0.12
				var pa := (a.get("position") as Vector2) + push
				var pb := (b.get("position") as Vector2) - push
				if is_point_walkable(pa):
					a.set("position", pa)
				if is_point_walkable(pb):
					b.set("position", pb)

func _tick_special_npc(u: Variant, dt: float) -> void:
	if u.call("is_dead") or u.call("is_downed"):
		return
	u.set("heal_support_cd", maxf(0.0, float(u.get("heal_support_cd")) - dt))
	# Rogue surgeon support heals nearby injured allies.
	if str(u.get("ai_style")) == "support" and float(u.get("heal_support_cd")) <= 0.0:
		for ally in actors:
			if ally == null or not is_instance_valid(ally) or str(ally.get("team")) != str(u.get("team")) or ally.call("is_dead"):
				continue
			if (ally.get("position") as Vector2).distance_to(u.get("position")) > 220.0:
				continue
			if _heal_random_part(ally, 25.0):
				u.set("heal_support_cd", 12.0)
				rings.append({"pos": ally.get("position"), "start_r": 10.0, "end_r": 48.0, "color": Color(0.45, 0.95, 0.65), "ttl": 0.5, "max_ttl": 0.5})
				break
		if float(u.get("heal_support_cd")) <= 0.0:
			u.set("heal_support_cd", 2.0)

	# Captain calls nearby idle bandits once at half torso durability.
	if str(u.get("archetype_id")) == "captain" and not bool(u.get("alarm_called")):
		var tr := float(u.body.get_part("torso")["hp"]) / maxf(1.0, float(u.body.get_part("torso")["max_hp"]))
		if tr < 0.5:
			u.set("alarm_called", true)
			var alerted := 0
			var squad_pos: Variant = get_selected_actor().get("position") if get_selected_actor() != null else u.get("position")
			for other in actors:
				if other == u or str(other.get("team")) != "bandit" or other.call("is_dead"):
					continue
				if (other.get("position") as Vector2).distance_to(u.get("position")) < 900.0:
					other.set("last_known_target_pos", squad_pos)
					other.set("heard_pos", squad_pos)
					other.set("has_heard_pos", true)
					other.set("alert_timer", 12.0)
					alerted += 1
					if alerted >= 2:
						break
			_play_sfx("alarm", u.get("position"))
			emit_signal("toast_requested", "赤锈队长拉响了警报！附近守卫正在向他靠拢。", Color(1.0, 0.45, 0.35))

	# Boss phases driven by torso integrity and limbs, not a single total HP pool.
	if str(u.get("archetype_id")) == "boss":
		var tr2 := float(u.body.get_part("torso")["hp"]) / maxf(1.0, float(u.body.get_part("torso")["max_hp"]))
		var new_phase := 1
		if u.body.is_downed():
			new_phase = 3
		elif tr2 <= 0.65 or u.body.is_destroyed("head"):
			new_phase = 2
		if new_phase != int(u.get("boss_phase")):
			u.set("boss_phase", new_phase)
			if new_phase == 2:
				emit_signal("toast_requested", "装配监工进入超频拆解阶段！注意地面红圈预警。", Color(1.0, 0.45, 0.75))
		u.set("boss_ring_cd", float(u.get("boss_ring_cd")) - dt)
		u.set("boss_repair_cd", float(u.get("boss_repair_cd")) - dt)
		# Activate overload rings when engaging squad within 560px.
		var target: Variant = _nearest_squad_target_for(u)
		if target != null and (u.get("position") as Vector2).distance_to(target.get("position")) < 560.0:
			if float(u.get("boss_ring_cd")) <= 0.0:
				u.set("boss_ring_cd", 7.0 if new_phase == 1 else 5.8)
				telegraphs.append({
					"pos": target.get("position"),
					"radius": 135.0,
					"remaining": 1.35,
					"total": 1.35,
					"kind": "shock",
					"owner_id": u.get("persistent_id"),
					"damage_leg": 22.0,
					"damage_other": 12.0,
				})
				_play_sfx("alarm", target.get("position"), -8.0, 1.2)
			if new_phase == 2 and float(u.get("boss_repair_cd")) <= 0.0:
				u.set("boss_repair_cd", 11.0)
				var healed := false
				for ally in actors:
					if str(ally.get("team")) == "hospital" and ally != u and not ally.call("is_dead") and (ally.get("position") as Vector2).distance_to(u.get("position")) < 260.0:
						if _heal_random_part(ally, 35.0):
							healed = true
							break
				if not healed:
					_heal_random_part(u, 25.0)
				rings.append({"pos": u.get("position"), "start_r": 20.0, "end_r": 180.0, "color": Color(0.95, 0.35, 0.85), "ttl": 0.65, "max_ttl": 0.65})

func _nearest_squad_target_for(u: Variant) -> Variant:
	var best: Variant = null
	var best_d := INF
	for s in active_party_units():
		if s.call("is_dead") or s.call("is_downed"):
			continue
		var d: float = (s.get("position") as Vector2).distance_to(u.get("position"))
		if d < best_d:
			best_d = d
			best = s
	return best

func _heal_random_part(u: Variant, amount: float) -> bool:
	var choices: Array = []
	for s in GameDataScript.SLOTS:
		if s == "core" or u.body.is_empty(s):
			continue
		var info: Dictionary = u.body.slot_info(s)
		if float(info["hp"]) < float(info["max_hp"]) - 1.0:
			choices.append(s)
	if choices.is_empty():
		return false
	var chosen := str(choices[rng.randi_range(0, choices.size() - 1)])
	u.body.call("heal_part", chosen, amount, true)
	return true

func _detonate_telegraph(tg: Dictionary) -> void:
	var p: Vector2 = tg["pos"]
	var rad := float(tg["radius"])
	_play_sfx("boss_slam", p, 2.0)
	rings.append({"pos": p, "start_r": 10.0, "end_r": rad, "color": Color(1.0, 0.45, 0.2), "ttl": 0.4, "max_ttl": 0.4})
	for i in range(24):
		particles_fx.append({"pos": p, "vel": Vector2(rng.randf_range(-180, 180), rng.randf_range(-180, 180)), "color": Color(1.0, 0.62, 0.25), "ttl": 0.6, "max_ttl": 0.6, "size": rng.randf_range(3, 7)})
	for u in actors:
		if u == null or str(u.get("team")) != "squad" or u.call("is_dead") or u.call("is_downed"):
			continue
		if (u.get("position") as Vector2).distance_to(p) <= rad:
			for slot in GameDataScript.SLOTS:
				if slot == "core" or u.body.is_empty(slot):
					continue
				var raw := float(tg.get("damage_leg", 22.0)) if slot in ["left_leg", "right_leg"] else float(tg.get("damage_other", 12.0))
				u.body.call("receive_hit", slot, raw, 4.0, "shock", rng)
			shake_amount = maxf(shake_amount, 9.0)

func _apply_acid(dt: float) -> void:
	for u in actors:
		if u == null or not is_instance_valid(u) or u.call("is_dead") or u.call("is_downed"):
			continue
		var p: Vector2 = u.get("position")
		var inside := false
		for r in acid_pools:
			if (r as Rect2).has_point(p):
				inside = true
				break
		if inside:
			for leg in ["left_leg", "right_leg"]:
				if not u.body.is_empty(leg):
					u.body.call("apply_environment", leg, 3.0 * dt)
			_add_float_text(p + Vector2(0, -40), "酸液腐蚀", Color(0.65, 0.95, 0.30), 11, "damage")

func _update_visual_fx(dt: float) -> void:
	for i in range(tracers.size() - 1, -1, -1):
		tracers[i]["ttl"] = float(tracers[i]["ttl"]) - dt
		if float(tracers[i]["ttl"]) <= 0.0:
			tracers.remove_at(i)
	for i in range(rings.size() - 1, -1, -1):
		rings[i]["ttl"] = float(rings[i]["ttl"]) - dt
		if float(rings[i]["ttl"]) <= 0.0:
			rings.remove_at(i)
	for i in range(particles_fx.size() - 1, -1, -1):
		particles_fx[i]["ttl"] = float(particles_fx[i]["ttl"]) - dt
		if float(particles_fx[i]["ttl"]) <= 0.0:
			particles_fx.remove_at(i)
		else:
			particles_fx[i]["pos"] = (particles_fx[i]["pos"] as Vector2) + (particles_fx[i]["vel"] as Vector2) * dt
			particles_fx[i]["vel"] = (particles_fx[i]["vel"] as Vector2) * maxf(0.0, 1.0 - dt * 4.0)
	for i in range(floating_texts.size() - 1, -1, -1):
		floating_texts[i]["ttl"] = float(floating_texts[i]["ttl"]) - dt
		if float(floating_texts[i]["ttl"]) <= 0.0:
			floating_texts.remove_at(i)
		else:
			floating_texts[i]["pos"] = (floating_texts[i]["pos"] as Vector2) + Vector2(0, -34.0 * dt)

func _on_q_toast(text: String, color: Color) -> void:
	emit_signal("toast_requested", text, color)

func _on_q_victory() -> void:
	emit_signal("victory_completed")

func _on_q_autosave() -> void:
	emit_signal("autosave_requested")

func set_damage_numbers_visible(enabled: bool) -> void:
	_show_damage_numbers = enabled

func _update_explored() -> void:
	for u in active_party_units():
		if u.call("is_dead"):
			continue
		var p: Vector2 = u.get("position")
		var cx := int(p.x / 120.0)
		var cy := int(p.y / 120.0)
		for dx in range(-3, 4):
			for dy in range(-3, 4):
				explored["%d,%d" % [cx + dx, cy + dy]] = true
	# Auto-activate beacons when squad approaches.
	var bmap: Dictionary = quest.world_flags.get("beacons_active", {})
	for obj in interactables:
		if str(obj.get("kind", "")) != "beacon":
			continue
		var bid := str(obj.get("beacon_id", ""))
		if bool(bmap.get(bid, false)):
			continue
		for u in active_party_units():
			if not u.call("is_dead") and (u.get("position") as Vector2).distance_to(obj["pos"]) <= 320.0:
				bmap[bid] = true
				emit_signal("toast_requested", "已激活信标：" + str(obj.get("title", "")) + "（按 M 快速移动）", Color(0.35, 0.95, 0.85))
				emit_signal("autosave_requested")
				break

func is_near_assembly_bench(pos: Vector2) -> bool:
	for obj in interactables:
		if str(obj.get("kind", "")) == "assembly" and pos.distance_to(obj["pos"]) <= 165.0:
			return true
	return false

func nearest_assembly_bench(pos: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var bd := INF
	for obj in interactables:
		if str(obj.get("kind", "")) == "assembly":
			var d := pos.distance_to(obj["pos"])
			if d < bd:
				bd = d
				best = obj
	return best

func party_wallets_tmp() -> Dictionary:
	return {"scrap": get_wallet()}

func _commit_wallet_tmp(w: Dictionary) -> void:
	_change_wallet(int(w.get("scrap", 0)) - get_wallet())

func try_recruit(actor: Variant, npc_id: String) -> Dictionary:
	var target: Variant = find_actor_by_id(npc_id)
	if target == null or target.call("is_dead"):
		return {"ok": false, "reason": "找不到可招募对象"}
	if str(target.get("role")) != "recruitable" and not bool(target.get("recruited")):
		return {"ok": false, "reason": "该对象不是可招募同伴"}
	if bool(target.get("recruited")):
		return roster_swap(npc_id)
	if actor != null and (actor.get("position") as Vector2).distance_to(target.get("position")) > 210.0:
		return {"ok": false, "reason": "需要靠近对方交谈（210 像素内）"}
	var cost := int(GameDataScript.archetype(str(target.get("archetype_id"))).get("recruit_cost", 0))
	if bool(quest.world_flags.get("anvil_free", false)) or bool(quest.is_side_done("camp_bounty")):
		cost = 0
	if get_wallet() < cost:
		return {"ok": false, "reason": "招募需要 %d 废料，当前废料不足" % cost}
	_change_wallet(-cost)
	target.set("recruited", true)
	target.set("team", "squad")
	target.set("role", "combat")
	target.set("hold_position", false)
	target.set("active_party", false)
	if active_party_ids.size() < 3:
		active_party_ids.append(npc_id)
		target.set("active_party", true)
		target.set("bench_index", active_party_ids.size())
	else:
		target.set("hold_position", true)
		target.set("position", _lm("base_bed") + Vector2(rng.randf_range(-60, 60), rng.randf_range(-40, 40)))
		target.set("home_pos", target.get("position"))
	_play_sfx("ui_confirm", target.get("position"))
	emit_signal("toast_requested", "%s 加入了队伍！" % str(target.get("display_name")) + ("" if target.get("active_party") else "（小队已满，进入后备名单）"), Color(0.38, 0.94, 0.78))
	return {"ok": true, "cost": cost, "message": target.get("display_name")}

func roster_swap(unit_id: String) -> Dictionary:
	var u: Variant = find_actor_by_id(unit_id)
	if u == null or not bool(u.get("recruited")) or u.call("is_dead"):
		return {"ok": false, "reason": "该角色不在可调配名单内"}
	if in_combat_near_squad():
		return {"ok": false, "reason": "战斗中无法从基地换入换出队员"}
	if bool(u.get("active_party")):
		if active_party_ids.size() <= 1:
			return {"ok": false, "reason": "至少保留一名外出队员"}
		active_party_ids.erase(unit_id)
		u.set("active_party", false)
		u.set("hold_position", true)
		u.set("has_move_order", false)
		u.set("order_attack_target", null)
		u.set("position", _place_open(_lm("base_bed") + Vector2(40, -50)))
		u.set("home_pos", u.get("position"))
		if selected_unit_id == unit_id:
			selected_unit_id = str(active_party_ids[0])
		return {"ok": true, "message": str(u.get("display_name")) + "回缝补站休整"}
	if active_party_ids.size() >= 3:
		return {"ok": false, "reason": "外出小队已满（最多 3 人），请先换出一名成员"}
	active_party_ids.append(unit_id)
	u.set("active_party", true)
	u.set("team", "squad")
	u.set("hold_position", false)
	u.set("bench_index", active_party_ids.size())
	u.set("position", _place_open(get_hero_position() + Vector2(-50, 40)))
	u.set("path_points", PackedVector2Array())
	return {"ok": true, "message": str(u.get("display_name")) + "已换入外出小队"}

func in_combat_near_squad() -> bool:
	for e in actors:
		if e == null or str(e.get("team")) not in ["bandit", "hospital"] or e.call("is_dead"):
			continue
		if str(e.get("ai_state")) not in ["chase", "attack"]:
			continue
		for s in active_party_units():
			if not s.call("is_dead") and (s.get("position") as Vector2).distance_to(e.get("position")) < 650.0:
				return true
	return false

func emergency_evacuate() -> Dictionary:
	var alive_any := false
	for u in active_party_units():
		if not u.call("is_dead"):
			alive_any = true
	if not alive_any:
		return {"ok": false, "reason": "外出小队成员全部死亡，无法救援撤回；请读取存档"}
	var cost := int(floor(float(get_wallet()) * 0.2))
	_change_wallet(-cost)
	var idx := 0
	var base_p := _lm("base_bed")
	for u in active_party_units():
		if u.get("carried_actor") != null:
			u.call("stop_carry")
		u.set("order_attack_target", null)
		u.set("has_move_order", false)
		u.set("path_points", PackedVector2Array())
		u.set("stun_timer", 0.0)
		# Non-core wear from emergency rescue.
		for s in ["head", "left_arm", "right_arm", "left_leg", "right_leg"]:
			if not u.body.is_empty(s) and float(u.body.get_part(s)["hp"]) > 0.0:
				var p: Dictionary = u.body.get_part(s)
				p["hp"] = maxf(1.0, float(p["hp"]) - float(p["max_hp"]) * 0.10)
		if not u.call("is_dead"):
			var torso: Dictionary = u.body.get_part("torso")
			if u.call("is_downed") or float(torso["hp"]) < float(torso["max_hp"]) * 0.25:
				torso["hp"] = float(torso["max_hp"]) * 0.25
				torso["bleed"] = 0.0
				u.body.emit_signal("part_changed", "torso")
				u.body.call("_emit_downed_transition")
		var spot := _place_open(base_p + Vector2(float(idx) * 56.0 - 50.0, -30.0))
		u.set("position", spot)
		u.set("ai_state", "idle")
		idx += 1
	selected_unit_id = str(active_party_ids[0]) if active_party_ids.size() > 0 else selected_unit_id
	camera_target = get_hero_position()
	emit_signal("autosave_requested")
	return {"ok": true, "message": "缝补站救援队已撤回小队（损失 %d 废料及部分外件耐久）" % cost, "cost": cost}

func _check_all_squad_dead() -> void:
	var list := active_party_units()
	if list.is_empty():
		return
	for u in list:
		if not u.call("is_dead"):
			return
	emit_signal("all_squad_dead")

func find_interactable(id: String) -> Dictionary:
	for obj in interactables:
		if str(obj.get("id", "")) == id:
			return obj
	return {}

func interact_nearest(actor: Variant) -> Dictionary:
	if actor == null or actor.call("is_dead") or actor.call("is_downed"):
		return {"ok": false, "reason": "当前角色无法互动（倒地或已死亡）"}
	var pos: Vector2 = actor.get("position")
	# Special NPC interactions take priority when very close.
	for npc_id in ["npc_lingqi", "npc_merchant", "npc_doctor", "recruit_alan", "recruit_anvil"]:
		var npc: Variant = find_actor_by_id(npc_id)
		if npc != null and (npc.get("position") as Vector2).distance_to(pos) <= 105.0:
			if npc_id == "npc_lingqi" and not bool(quest.is_side_done("rescue_lingqi")):
				var r: Dictionary = quest.call("rescue_lingqi", true, npc.body)
				if bool(r.get("ok", false)):
					grant_squad_xp(int(r.get("xp", 0)))
					npc.set("recruited", true)
					npc.set("team", "squad")
					npc.set("role", "combat")
					npc.set("hold_position", false)
					if active_party_ids.size() < 3:
						active_party_ids.append(npc_id)
						npc.set("active_party", true)
						npc.set("bench_index", active_party_ids.size())
					else:
						npc.set("hold_position", true)
						npc.set("position", _lm("base_bed") + Vector2(80, 0))
						npc.set("home_pos", npc.get("position"))
				return r
			if npc_id in ["recruit_alan", "recruit_anvil"] and not bool(npc.get("recruited")):
				var cost := int(GameDataScript.archetype(str(npc.get("archetype_id"))).get("recruit_cost", 0))
				if cost == 0 or bool(quest.world_flags.get("anvil_free", false)):
					return try_recruit(actor, npc_id)
				return {"ok": true, "modal": "recruit", "npc_id": npc_id, "message": "打开招募确认"}
			if npc_id == "npc_merchant":
				return {"ok": true, "modal": "trade", "npc_id": npc_id, "message": "与老铁交易"}
			if npc_id == "npc_doctor":
				return {"ok": true, "modal": "doctor", "npc_id": npc_id, "message": "与白芷医生交谈"}

	# Side quest turn-in when standing near quest givers (handled via explicit modal buttons too).
	var best_obj: Dictionary = {}
	var best_score := 999999.0
	for obj in interactables:
		var max_r := 150.0 if str(obj["kind"]) == "assembly" else (125.0 if str(obj["kind"]) == "gate" else 105.0)
		var d := pos.distance_to(obj["pos"])
		if d > max_r:
			continue
		var priority := 10.0
		match str(obj["kind"]):
			"terminal", "gate", "power_box":
				priority = 1.0
			"beacon", "crate":
				priority = 2.0 if not bool(obj.get("used", false)) else 8.0
			"assembly":
				priority = 4.0
			"salvage":
				priority = 5.0 if float(obj.get("cooldown", 0.0)) <= 0.0 else 9.0
		var score := priority * 100.0 + d
		if score < best_score:
			best_score = score
			best_obj = obj
	# Ground loot competes cleanly.
	for l in ground_loot:
		var d2 := pos.distance_to(l["pos"])
		if d2 <= 105.0:
			var score2 := 350.0 + d2
			if score2 < best_score:
				best_score = score2
				best_obj = {"kind": "ground_loot", "id": l["id"]}
	if not best_obj.is_empty():
		return interact_by_id(actor, str(best_obj["id"]))
	# Ready side quest hand-ins can be done via HUD; otherwise helpful hint.
	return {"ok": false, "reason": "附近没有可互动的对象（靠近箱子、NPC、装配台或地面战利品再按 E）"}

func interact_by_id(actor: Variant, obj_id: String) -> Dictionary:
	if actor == null or actor.call("is_dead") or actor.call("is_downed"):
		return {"ok": false, "reason": "当前角色无法互动"}
	# Ground loot bag by id.
	for l in ground_loot:
		if str(l.get("id", "")) == obj_id:
			if (actor.get("position") as Vector2).distance_to(l["pos"]) > 120.0:
				return {"ok": false, "reason": "距离战利品太远"}
			return {"ok": true, "modal": "loot", "loot_id": obj_id, "message": str(l.get("label", "战利品"))}
	var obj := find_interactable(obj_id)
	if obj.is_empty():
		return {"ok": false, "reason": "目标不存在"}
	var pos: Vector2 = actor.get("position")
	var max_r := 105.0
	match str(obj["kind"]):
		"assembly":
			max_r = 165.0
		"gate":
			max_r = 130.0
	if pos.distance_to(obj["pos"]) > max_r:
		return {"ok": false, "reason": "距离太远，请靠近后再互动（当前 %d 像素）" % int(pos.distance_to(obj["pos"]))}

	match str(obj["kind"]):
		"terminal":
			var wt := party_wallets_tmp()
			var r: Dictionary = {}
			var qflags: Dictionary = quest.get("flags")
			if not bool(qflags.get("terminal_on", false)):
				r = quest.call("repair_terminal", party_invs(), wt)
			elif bool(qflags.get("power_installed")) and bool(qflags.get("captain_key")) and bool(qflags.get("boss_defeated")) and not bool(qflags.get("central_core_installed")) and party_item_count("central_core") > 0:
				r = quest.call("upload_central_core", party_invs())
			else:
				return {"ok": true, "modal": "map", "message": "终端在线，打开区域地图"}
			_commit_wallet_tmp(wt)
			if int(r.get("xp", 0)) > 0:
				grant_squad_xp(int(r["xp"]))
			if str(r.get("message", "")) != "":
				emit_signal("toast_requested", str(r["message"]), Color(0.4, 0.95, 0.8) if bool(r["ok"]) else Color(1.0, 0.55, 0.4))
			r["toast_done"] = true
			return r
		"power_box":
			if bool(obj.get("used", false)) or bool(quest.world_flags.get("power_box_looted", false)):
				return {"ok": false, "reason": "变电站控制箱已经被搜空"}
			var rp: Dictionary = quest.call("power_component_found", party_invs())
			if bool(rp["ok"]):
				obj["used"] = true
				actor.inventory.call("add_item", "ammo", 20)
				actor.inventory.call("add_item", "repair_kit", 1)
				grant_squad_xp(int(rp.get("xp", 0)))
			return rp
		"gate":
			var rg: Dictionary = quest.call("open_hospital_gate", party_invs())
			if bool(rg.get("ok", false)):
				set_hospital_open(true)
				emit_signal("toast_requested", str(rg.get("message", "门禁开启")), Color(0.35, 0.92, 0.95))
			return rg
		"assembly":
			return {"ok": true, "modal": "assembly", "near_bench": true, "message": "打开装配台"}
		"stash":
			return {"ok": true, "modal": "stash", "near_stash": true, "message": "打开共享仓库"}
		"bed":
			var cd := float(obj.get("cooldown", 0.0))
			if cd > 0.0:
				return {"ok": false, "reason": "休整床准备中（剩余 %d 秒）" % int(cd)}
			var healed := 0
			for s in ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg"]:
				if not actor.body.is_empty(s) and str(actor.body.slot_info(s)["material"]) == "flesh":
					var mhp := float(actor.body.get_part(s)["max_hp"])
					healed += int(round(actor.body.call("heal_part", s, mhp * 0.35, false)))
			actor.body.call("reduce_bleeding", 6.0)
			obj["cooldown"] = 25.0
			_play_sfx("heal", pos)
			return {"ok": true, "message": "休整完成：血肉部件恢复、出血降低（%d 点恢复）" % healed}
		"salvage":
			var scd := float(obj.get("cooldown", 0.0))
			if scd > 0.0:
				return {"ok": false, "reason": "废铁堆尚未刷新（剩余 %d 秒）" % int(scd)}
			obj["cooldown"] = float(GameDataScript.balance.get("salvage_respawn_sec", 120.0))
			var sr: Dictionary = GameDataScript.loot["salvage_rewards"]
			var scrap := rng.randi_range(int(sr["scrap"][0]), int(sr["scrap"][1]))
			_change_wallet(scrap)
			var extra := ""
			if rng.randf() < float(sr.get("ammo_chance", 0.3)):
				actor.inventory.call("add_item", "ammo", 12)
				extra += "、12 发弹药"
			if rng.randf() < float(sr.get("kit_chance", 0.2)):
				actor.inventory.call("add_item", "repair_kit", 1)
				extra += "、1 个维修包"
			_play_sfx("pickup", pos)
			return {"ok": true, "message": "采集废料 +%d%s" % [scrap, extra]}
		"crate":
			if bool(obj.get("used", false)):
				return {"ok": false, "reason": "这个箱子已经搜空了"}
			obj["used"] = true
			var got := 0
			for e in obj.get("items", []):
				if str(e.get("id", "")) == "surgical_case":
					quest.side["medic_box"]["has_item"] = true
				actor.inventory.call("insert_entry", (e as Dictionary).duplicate(true))
				got += 1
			var sc := int(obj.get("scrap", 0))
			if sc > 0:
				_change_wallet(sc)
			obj["items"] = []
			obj["scrap"] = 0
			_play_sfx("pickup", pos)
			return {"ok": true, "message": "搜刮完成：%d 组物资%s" % [got, ("，废料 +" + str(sc)) if sc > 0 else ""]}
		"beacon":
			var bid := str(obj.get("beacon_id", "base"))
			(quest.world_flags.get("beacons_active") as Dictionary)[bid] = true
			return {"ok": true, "message": "信标已激活，按 M 可快速移动到此"}
	return {"ok": false, "reason": "无法互动的类型"}

func field_heal(actor: Variant, preferred_slot: String = "") -> Dictionary:
	if actor == null:
		return {"ok": false, "reason": "没有选中的角色"}
	var eng := int(actor.stats.get("attrs").get("engineering", 5))
	var r: Dictionary = MedicalScript.field_treat(actor.body, actor.inventory, eng, preferred_slot)
	if bool(r["ok"]):
		_play_sfx("heal", actor.get("position"))
	emit_signal("toast_requested", str(r.get("message", r.get("reason", ""))), Color(0.45, 0.95, 0.70) if bool(r["ok"]) else Color(1.0, 0.58, 0.45))
	r["toast_done"] = true
	return r

func use_pulse(actor: Variant) -> Dictionary:
	if actor == null or not bool(actor.call("try_start_pulse")):
		return {"ok": false, "reason": "脉冲冷却中或当前状态无法释放"}
	_play_sfx("pulse", actor.get("position"))
	rings.append({"pos": actor.get("position"), "start_r": 15.0, "end_r": 135.0, "color": Color(0.35, 0.95, 1.0), "ttl": 0.5, "max_ttl": 0.5})
	var eng := int(actor.stats.get("attrs").get("engineering", 5))
	var raw := float(GameDataScript.balance.get("pulse_base_damage", 8.0)) + float(eng) * 0.8
	var hit_count := 0
	for enemy in actors:
		if not is_hostile(actor, enemy) or enemy.call("is_dead") or enemy.call("is_downed"):
			continue
		if (enemy.get("position") as Vector2).distance_to(actor.get("position")) > 135.0:
			continue
		hit_count += 1
		enemy.set("stun_timer", maxf(float(enemy.get("stun_timer")), 0.35 if str(enemy.get("archetype_id")) != "boss" else 0.15))
		# Damage up to three non-core installed parts (prioritize legs and arms).
		var slots := ["left_leg", "right_leg", "right_arm"]
		for s in slots:
			if enemy.body.is_empty(s):
				continue
			enemy.body.call("receive_hit", s, raw, 4.0, "shock", rng)
		_add_float_text((enemy.get("position") as Vector2) + Vector2(0, -56), "脉冲震击", Color(0.38, 0.95, 1.0), 13, "info")
	emit_signal("toast_requested", "战术脉冲释放：命中 %d 名敌人" % hit_count, Color(0.38, 0.92, 1.0))
	return {"ok": true, "targets": hit_count}

func bench_assemble(operator: Variant, target: Variant, slot: String, item_uid: String, confirm_core: bool = false) -> Dictionary:
	var near := is_near_assembly_bench(operator.get("position")) or (target != null and is_near_assembly_bench(target.get("position")))
	var eng := int(operator.stats.get("attrs").get("engineering", 5))
	var wt := {"scrap": get_wallet()}
	var r: Dictionary = MedicalScript.assemble(target.body, operator.inventory, slot, item_uid, wt, near, eng, confirm_core)
	_commit_wallet_tmp(wt)
	if bool(r.get("ok", false)):
		quest.stats["limbs_replaced"] = int(quest.stats.get("limbs_replaced", 0)) + 1
		_play_sfx("ui_confirm", target.get("position"))
		rings.append({"pos": target.get("position"), "start_r": 8.0, "end_r": 60.0, "color": Color(0.35, 1.0, 0.88), "ttl": 0.6, "max_ttl": 0.6})
	emit_signal("toast_requested", str(r.get("message", r.get("reason", ""))), Color(0.42, 0.96, 0.85) if bool(r["ok"]) else (Color(1.0, 0.82, 0.35) if bool(r.get("need_confirm", false)) else Color(1.0, 0.55, 0.45)))
	r["toast_done"] = true
	return r

func bench_repair_slot(operator: Variant, target: Variant, slot: String, full: bool = false) -> Dictionary:
	var near := is_near_assembly_bench(operator.get("position")) or is_near_assembly_bench(target.get("position"))
	if not near:
		return {"ok": false, "reason": "需在装配台 165 像素内操作"}
	var eng := int(operator.stats.get("attrs").get("engineering", 5))
	var wt := {"scrap": get_wallet()}
	var r: Dictionary = MedicalScript.bench_repair(target.body, operator.inventory, wt, slot, eng, full)
	_commit_wallet_tmp(wt)
	if bool(r.get("ok", false)):
		_play_sfx("ui_confirm", target.get("position"))
	emit_signal("toast_requested", str(r.get("message", r.get("reason", ""))), Color(0.42, 0.96, 0.85) if bool(r["ok"]) else Color(1.0, 0.55, 0.45))
	r["toast_done"] = true
	return r

func repair_backpack_entry(operator: Variant, entry_uid: String, full: bool = false) -> Dictionary:
	if operator == null:
		return {"ok": false, "reason": "没有选中的角色"}
	var entry: Dictionary = operator.inventory.find_entry(entry_uid)
	if entry.is_empty():
		return {"ok": false, "reason": "物品不存在"}
	var near := is_near_assembly_bench(operator.get("position"))
	if not near:
		# Away from bench, pre-repair is allowed only when matching consumable exists (no hidden scrap charge).
		var def := GameDataScript.part_def(str(entry["id"]))
		var mat := str(def.get("material", "flesh"))
		var has_mat := false
		if mat == "flesh":
			has_mat = int(operator.inventory.count_id("med_gel")) > 0
		else:
			has_mat = int(operator.inventory.count_id("repair_kit")) > 0 or (mat == "synthetic" and int(operator.inventory.count_id("med_gel")) > 0)
		if not has_mat:
			return {"ok": false, "reason": "没有对应修理耗材；请到装配台使用废料代修"}
	var eng := int(operator.stats.get("attrs").get("engineering", 5))
	var wt := {"scrap": get_wallet()}
	var r: Dictionary = MedicalScript.repair_backpack_part(operator.inventory, wt, entry_uid, eng, full)
	_commit_wallet_tmp(wt)
	if bool(r.get("ok", false)):
		_play_sfx("ui_confirm", operator.get("position"))
	emit_signal("toast_requested", str(r.get("message", r.get("reason", ""))), Color(0.42, 0.96, 0.85) if bool(r["ok"]) else Color(1.0, 0.55, 0.45))
	r["toast_done"] = true
	return r

func use_backpack_item(operator: Variant, entry_uid: String) -> Dictionary:
	var e: Dictionary = operator.inventory.find_entry(entry_uid)
	if e.is_empty():
		return {"ok": false, "reason": "物品不存在"}
	var id := str(e["id"])
	if id == "med_gel":
		return field_heal(operator)
	elif id == "repair_kit":
		# Use repair kit on most damaged metal part or torso emergency.
		var best := ""
		var worst := 0.0
		for s in GameDataScript.SLOTS:
			if s == "core" or operator.body.is_destroyed(s):
				continue
			var mat := str(operator.body.slot_info(s)["material"])
			if mat == "metal" or mat == "synthetic":
				var loss := 1.0 - float(operator.body.slot_info(s)["ratio"])
				if loss > worst:
					worst = loss
					best = s
		if operator.body.is_downed():
			var mat := str(operator.body.slot_info("torso").get("material", "metal"))
			if mat != "flesh":
				return field_heal(operator)
		if best != "" and (operator.inventory.remove_item("repair_kit", 1)):
			var mhp := float(operator.body.get_part(best)["max_hp"])
			operator.body.call("heal_part", best, mhp * (0.40 + maxf(0, int(operator.stats.get("attrs").get("engineering", 5)) - 5) * 0.02), false)
			_play_sfx("heal", operator.get("position"))
			return {"ok": true, "message": "已用维修包修理" + str(GameDataScript.SLOT_NAMES[best])}
		return {"ok": false, "reason": "当前没有适合用维修包修复的受损金属部件"}
	elif id == "ration":
		if operator.inventory.remove_item("ration", 1):
			operator.stats.set("well_fed_timer", 120.0)
			# Heal lowest non-destroyed non-core part 10 hp.
			var low_s := ""
			var low_r := 2.0
			for s in GameDataScript.SLOTS:
				if s != "core" and not operator.body.is_destroyed(s):
					var rr := float(operator.body.slot_info(s)["ratio"])
					if rr < low_r:
						low_r = rr
						low_s = s
			if low_s != "":
				operator.body.call("heal_part", low_s, 10.0, false)
			_play_sfx("heal", operator.get("position"))
			return {"ok": true, "message": "享用强化口粮：获得 120 秒饱食增益（移速与命中提升）"}
	return {"ok": false, "reason": "该物品不能直接使用；部件需在装配台安装或预修"}

func drop_backpack_entry(operator: Variant, entry_uid: String) -> Dictionary:
	var e: Dictionary = operator.inventory.find_entry(entry_uid)
	if e.is_empty():
		return {"ok": false, "reason": "物品不存在"}
	if GameDataScript.item_kind(str(e["id"])) == "quest":
		return {"ok": false, "reason": "关键任务物品不能丢弃"}
	var removed: Dictionary = operator.inventory.call("take_entry", entry_uid)
	if removed.is_empty():
		return {"ok": false, "reason": "丢弃失败"}
	ground_loot.append({"id": "drop_%d" % rng.randi_range(100000, 9999999), "pos": (operator.get("position") as Vector2) + Vector2(22, 12), "items": [removed], "part_slots": {}, "scrap": 0, "label": "丢弃的" + GameDataScript.item_name(str(removed["id"])), "ttl": 240.0, "source_actor_id": ""})
	return {"ok": true, "message": "已放在脚边（可稍后拾回）"}

# --- Shop & Doctor & Stash & Loot ---

func _generate_shop_stock() -> void:
	_shop_stock.clear()
	for s in GameDataScript.SLOTS:
		for series in ["flesh", "scrap"]:
			var id := "part_%s_%s" % [series, s]
			var e := GameDataScript.make_item_entry(id)
			_shop_stock.append(_with_price(e))
	var special_ids := ["part_agile_left_arm", "part_agile_right_leg", "part_industrial_torso", "part_industrial_left_leg", "part_agile_head", "part_industrial_core"]
	for pid in special_ids:
		_shop_stock.append(_with_price(GameDataScript.make_item_entry(pid)))
	for wid in GameDataScript.loot.get("shop_weapons", []):
		_shop_stock.append(_with_price(GameDataScript.make_item_entry(str(wid))))
	for cid in [["med_gel", 16], ["repair_kit", 12], ["ammo", 260], ["ration", 14]]:
		_shop_stock.append(_with_price(GameDataScript.make_item_entry(str(cid[0]), int(cid[1]))))

func _with_price(e: Dictionary) -> Dictionary:
	var d := e.duplicate(true)
	d["unit_price"] = _compute_shop_buy_unit(str(d["id"]), float(d.get("hp", 0.0)), float(d.get("max_hp", 0.0)))
	return d

func _compute_shop_buy_unit(id: String, hp: float, max_hp: float) -> int:
	var v := float(GameDataScript.item_value(id))
	var mult := 0.85 if bool(quest.world_flags.get("merchant_discount", false)) else 1.0
	if id == "med_gel" and bool(quest.world_flags.get("doctor_discount", false)):
		mult *= 0.9
	var hp_mult := 1.0
	if GameDataScript.item_kind(id) == "part" and max_hp > 0.0:
		hp_mult = 0.3 + 0.7 * clampf(hp / max_hp, 0.0, 1.0)
	return maxi(1, int(round(v * mult * hp_mult)))

func get_shop_stock() -> Array:
	return _shop_stock

func buy_from_shop(stock_uid: String, buyer: Variant, quantity: int = 1) -> Dictionary:
	for i in range(_shop_stock.size()):
		var st: Dictionary = _shop_stock[i]
		if str(st["uid"]) != stock_uid:
			continue
		if buyer == null:
			return {"ok": false, "reason": "没有买家"}
		var have := int(st.get("count", 1))
		var qty := mini(have, maxi(1, quantity))
		if GameDataScript.item_kind(str(st["id"])) != "consumable":
			qty = 1
		var unit := _compute_shop_buy_unit(str(st["id"]), float(st.get("hp", 0.0)), float(st.get("max_hp", 0.0)))
		var total := unit * qty
		if get_wallet() < total:
			return {"ok": false, "reason": "废料不足：需要 %d 废料" % total}
		_change_wallet(-total)
		buyer.inventory.call("add_item", str(st["id"]), qty, float(st.get("hp", -1.0)))
		if GameDataScript.item_kind(str(st["id"])) != "consumable" or qty >= have:
			_shop_stock.remove_at(i)
		else:
			st["count"] = have - qty
			_shop_stock[i] = st
		_play_sfx("pickup", buyer.get("position"))
		return {"ok": true, "message": "购入%s ×%d（花费 %d 废料）" % [GameDataScript.item_name(str(st["id"])), qty, total], "cost": total}
	return {"ok": false, "reason": "商店货架上没有该物品"}

func sell_to_shop(seller: Variant, entry_uid: String) -> Dictionary:
	if seller == null:
		return {"ok": false, "reason": "没有卖家"}
	var e: Dictionary = seller.inventory.find_entry(entry_uid)
	if e.is_empty():
		return {"ok": false, "reason": "物品不存在"}
	var id := str(e["id"])
	if GameDataScript.item_kind(id) == "quest" or id == "fists":
		return {"ok": false, "reason": "任务物品不能出售"}
	var base := float(GameDataScript.item_value(id))
	var ratio_sell := 0.58 if bool(quest.world_flags.get("merchant_discount", false)) else 0.50
	var hp_mult := 1.0
	if GameDataScript.item_kind(id) == "part" and float(e.get("max_hp", 0.0)) > 0.0:
		hp_mult = 0.3 + 0.7 * clampf(float(e["hp"]) / float(e["max_hp"]), 0.0, 1.0)
	var unit := maxi(1, int(round(base * ratio_sell * hp_mult)))
	var removed: Dictionary = seller.inventory.call("remove_entry", entry_uid, 1)
	if removed.is_empty():
		return {"ok": false, "reason": "取出出售物失败"}
	_change_wallet(unit)
	_play_sfx("pickup", seller.get("position"))
	return {"ok": true, "message": "售出%s（+%d 废料）" % [GameDataScript.item_name(id), unit], "price": unit}

func use_doctor_service(actor: Variant, mode: String) -> Dictionary:
	var doc: Variant = find_actor_by_id("npc_doctor")
	if doc != null and actor != null and (doc.get("position") as Vector2).distance_to(actor.get("position")) > 175.0:
		return {"ok": false, "reason": "需要站在白芷医生身旁接受治疗"}
	var free_first := mode == "body" and not bool(quest.world_flags.get("free_clinic_used", false))
	var discounted := bool(quest.world_flags.get("doctor_discount", false))
	var bodies: Array = []
	for u in active_party_units():
		if not u.call("is_dead"):
			bodies.append(u.body)
	var wt := {"scrap": get_wallet()}
	var r: Dictionary = MedicalScript.clinic_treatment(bodies, wt, free_first, discounted, mode)
	_commit_wallet_tmp(wt)
	if bool(r.get("ok", false)):
		if free_first:
			quest.world_flags["free_clinic_used"] = true
		_play_sfx("heal", actor.get("position"))
	emit_signal("toast_requested", str(r.get("message", r.get("reason", ""))), Color(0.45, 0.95, 0.72) if bool(r["ok"]) else Color(1.0, 0.55, 0.45))
	return r

func _stash_obj() -> Variant:
	var gs := _gs()
	if gs != null and gs.get("stash") != null:
		return gs.get("stash")
	if _standalone_stash == null:
		_standalone_stash = InvScript.new()
		add_child(_standalone_stash)
	return _standalone_stash

func stash_transfer(actor: Variant, entry_uid: String, to_stash: bool) -> Dictionary:
	if actor == null or (actor.get("position") as Vector2).distance_to(_lm("base_stash")) > 175.0:
		return {"ok": false, "reason": "需要站在缝补站共享仓库旁"}
	var src: Variant = actor.inventory if to_stash else _stash_obj()
	var dst: Variant = _stash_obj() if to_stash else actor.inventory
	var e: Dictionary = src.call("take_entry", entry_uid)
	if e.is_empty():
		return {"ok": false, "reason": "物品不存在"}
	dst.call("insert_entry", e)
	_play_sfx("ui_click", actor.get("position"))
	return {"ok": true, "message": "已存入仓库" if to_stash else "已取出到背包"}

func _find_loot(loot_id: String) -> Dictionary:
	for l in ground_loot:
		if str(l.get("id", "")) == loot_id:
			return l
	return {}

func take_loot_item(loot_id: String, entry_uid: String, taker: Variant) -> Dictionary:
	var l := _find_loot(loot_id)
	if l.is_empty():
		return {"ok": false, "reason": "这堆战利品已被拿走或消失"}
	if taker == null or (taker.get("position") as Vector2).distance_to(l["pos"]) > 135.0:
		return {"ok": false, "reason": "距离战利品太远"}
	var items: Array = l.get("items", [])
	for i in range(items.size()):
		if str(items[i]["uid"]) == entry_uid:
			var e: Dictionary = items[i]
			taker.inventory.call("insert_entry", e.duplicate(true))
			items.remove_at(i)
			l["items"] = items
			_consume_corpse_part_marker(l, str(entry_uid))
			_play_sfx("pickup", taker.get("position"))
			_cleanup_empty_loot(l)
			return {"ok": true, "message": "已拾取" + GameDataScript.item_name(str(e["id"]))}
	return {"ok": false, "reason": "该物品已不在此战利品堆中"}

func take_loot_all(loot_id: String, taker: Variant) -> Dictionary:
	var l := _find_loot(loot_id)
	if l.is_empty():
		return {"ok": false, "reason": "战利品已消失"}
	if taker == null or (taker.get("position") as Vector2).distance_to(l["pos"]) > 135.0:
		return {"ok": false, "reason": "距离战利品太远"}
	var count := (l.get("items", []) as Array).size()
	var scrap := int(l.get("scrap", 0))
	for e in l.get("items", []).duplicate(true):
		taker.inventory.call("insert_entry", (e as Dictionary).duplicate(true))
		if l.get("part_slots", {}).has(str(e["uid"])):
			_consume_corpse_part_marker(l, str(e["uid"]))
	if scrap > 0:
		_change_wallet(scrap)
	l["items"] = []
	l["scrap"] = 0
	ground_loot.erase(l)
	_play_sfx("pickup", taker.get("position"))
	return {"ok": true, "message": "拿取全部：%d 组物品%s" % [count, ("，废料 +" + str(scrap)) if scrap > 0 else ""]}

func _consume_corpse_part_marker(l: Dictionary, entry_uid: String) -> void:
	var ps: Dictionary = l.get("part_slots", {})
	if not ps.has(entry_uid):
		return
	var slot := str(ps[entry_uid])
	ps.erase(entry_uid)
	var src: Variant = find_actor_by_id(str(l.get("source_actor_id", "")))
	if src != null and is_instance_valid(src) and src.body.has_part(slot):
		src.body.call("detach_or_clear", slot)

func _cleanup_empty_loot(l: Dictionary) -> void:
	if (l.get("items", []) as Array).is_empty() and int(l.get("scrap", 0)) <= 0:
		ground_loot.erase(l)

func fast_travel_to_beacon(beacon_id: String) -> Dictionary:
	if not bool(quest.world_flags.get("beacons_unlocked", false)):
		return {"ok": false, "reason": "先修复缝补站信号终端以激活信标网络"}
	if not bool(quest.world_flags.get("beacons_active", {}).get(beacon_id, false)):
		return {"ok": false, "reason": "该信标尚未激活（靠近信标 320 像素内自动激活）"}
	if fast_travel_cd > 0.0:
		return {"ok": false, "reason": "快行冷却中（%d 秒）" % int(ceil(fast_travel_cd))}
	if in_combat_near_squad():
		return {"ok": false, "reason": "战斗中无法启动信标快行"}
	var target_pos := Vector2.ZERO
	var found := false
	for obj in interactables:
		if str(obj.get("kind", "")) == "beacon" and str(obj.get("beacon_id", "")) == beacon_id:
			target_pos = obj["pos"]
			found = true
	if not found:
		return {"ok": false, "reason": "信标不存在"}
	var idx := 0
	for u in active_party_units():
		u.set("order_attack_target", null)
		u.set("has_move_order", false)
		u.set("path_points", PackedVector2Array())
		u.set("position", _place_open(target_pos + Vector2(float(idx) * 42.0 - 42.0, 50.0)))
		idx += 1
	fast_travel_cd = 20.0
	camera_target = target_pos + Vector2(0, 50)
	_update_explored()
	_play_sfx("ui_confirm", target_pos)
	return {"ok": true, "message": "信标快行抵达目的地"}

# --- Save / Load snapshots ---

func capture_save_data() -> Dictionary:
	var gs := _gs()
	var containers := {}
	for obj in interactables:
		containers[str(obj["id"])] = {
			"used": bool(obj.get("used", false)),
			"cooldown": float(obj.get("cooldown", 0.0)),
			"items": (obj.get("items", []) as Array).duplicate(true),
			"scrap": int(obj.get("scrap", 0)),
		}
	var loot_out: Array = []
	for l in ground_loot:
		var p: Vector2 = l["pos"]
		loot_out.append({
			"id": l["id"],
			"pos": [p.x, p.y],
			"items": (l["items"] as Array).duplicate(true),
			"part_slots": (l.get("part_slots", {}) as Dictionary).duplicate(true),
			"scrap": int(l.get("scrap", 0)),
			"label": l.get("label", "战利品"),
			"ttl": float(l.get("ttl", 180.0)),
			"source_actor_id": l.get("source_actor_id", ""),
		})
	var actor_snaps: Array = []
	for u in actors:
		if u != null and is_instance_valid(u) and not u.call("is_dead"):
			actor_snaps.append(u.call("serialize_actor"))
	var dead_ids := _dead_id_list.duplicate()
	for u in actors:
		if u != null and is_instance_valid(u) and u.call("is_dead") and not dead_ids.has(str(u.get("persistent_id"))):
			dead_ids.append(str(u.get("persistent_id")))
	var pw := _play_time
	return {
		"version": SAVE_VERSION,
		"app_version": "1.0.0",
		"saved_at": Time.get_datetime_string_from_system(),
		"play_time": pw,
		"difficulty": str(gs.get("difficulty")) if gs != null else "normal",
		"seed": int(rng.seed),
		"rng_state": str(rng.state),
		"game_hours": _game_hours,
		"wallet_scrap": get_wallet(),
		"stash": _stash_obj().call("serialize"),
		"quest": quest.call("serialize"),
		"world_flags": (quest.world_flags as Dictionary).duplicate(true),
		"active_unit_id": selected_unit_id,
		"active_party_ids": active_party_ids.duplicate(),
		"actors": actor_snaps,
		"dead_actor_ids": dead_ids,
		"containers": containers,
		"ground_loot": loot_out,
		"shop_stock": _shop_stock.duplicate(true),
		"explored": explored.keys(),
		"stats": (quest.stats as Dictionary).duplicate(true),
		"victory_achieved": bool(quest.world_flags.get("victory_achieved", false)),
	}

func restore_save_data(data: Dictionary) -> bool:
	var valid: Dictionary = SaveScript.validate_data(data)
	if not bool(valid.get("ok", false)):
		emit_signal("toast_requested", "读档失败：" + str(valid.get("reason", "存档无效")), Color(1.0, 0.4, 0.4))
		return false
	var d: Dictionary = valid["data"]
	_unbind_quest()
	_clear_world_nodes()
	_ensure_quest_bound()
	processed_reset()

	quest.call("deserialize", d.get("quest", {}))
	rng.seed = int(d.get("seed", 12345))
	rng.state = int(str(d.get("rng_state", str(rng.seed))))
	_game_hours = float(d.get("game_hours", 8.5))
	_play_time = float(d.get("play_time", 0.0))

	var gs := _gs()
	if gs != null:
		gs.set("difficulty", str(d.get("difficulty", "normal")))
		gs.set("wallet_scrap", int(d.get("wallet_scrap", 0)))
		gs.emit_signal("wallet_changed", int(d.get("wallet_scrap", 0)))
		gs.set("play_time", _play_time)
		gs.set("victory_achieved", bool(d.get("victory_achieved", false)))
	else:
		_standalone_wallet["scrap"] = int(d.get("wallet_scrap", 0))

	_build_static_geometry()
	_build_interactables()
	_build_props_and_ground()
	# Default walls built with closed gate; sync hospital state.
	hospital_open = false
	set_hospital_open(bool(quest.world_flags.get("hospital_open", false)))

	var cont: Dictionary = d.get("containers", {})
	for obj in interactables:
		var oid := str(obj["id"])
		if cont.has(oid) and cont[oid] is Dictionary:
			obj["used"] = bool(cont[oid].get("used", false))
			obj["cooldown"] = maxf(0.0, float(cont[oid].get("cooldown", 0.0)))
			obj["items"] = (cont[oid].get("items", []) as Array).duplicate(true)
			obj["scrap"] = int(cont[oid].get("scrap", 0))

	if (d.get("shop_stock", []) as Array).is_empty():
		_generate_shop_stock()
	else:
		_shop_stock = (d.get("shop_stock", []) as Array).duplicate(true)

	_stash_obj().call("deserialize", d.get("stash", []))
	_dead_id_list.clear()
	_processed_death.clear()
	for did in d.get("dead_actor_ids", []):
		var s := str(did)
		if not _dead_id_list.has(s):
			_dead_id_list.append(s)
		_processed_death[s] = true

	for rec in d.get("actors", []):
		if not (rec is Dictionary):
			continue
		var pid := str(rec.get("persistent_id", ""))
		if pid == "" or _dead_id_list.has(pid):
			continue
		var arch_id := str(rec.get("archetype_id", "scavenger"))
		var pos_arr: Array = rec.get("pos", [1000, 1000])
		var start_pos := _place_open(Vector2(float(pos_arr[0]), float(pos_arr[1])))
		var u = spawn_actor(arch_id, start_pos, {"persistent_id": pid, "team": rec.get("team", "squad")})
		u.call("deserialize_actor", rec)
		u.set("position", _place_open(u.get("position")))
		u.set("ai_target", null)
		u.set("path_goal", Vector2(-99999, -99999))
	ground_loot.clear()
	for l in d.get("ground_loot", []):
		if not (l is Dictionary):
			continue
		var pa: Array = l.get("pos", [0, 0])
		ground_loot.append({
			"id": str(l.get("id", "loot_restored")),
			"pos": Vector2(float(pa[0]), float(pa[1])),
			"items": (l.get("items", []) as Array).duplicate(true),
			"part_slots": (l.get("part_slots", {}) as Dictionary).duplicate(true),
			"scrap": int(l.get("scrap", 0)),
			"label": str(l.get("label", "战利品")),
			"ttl": maxf(5.0, float(l.get("ttl", 180.0))),
			"source_actor_id": str(l.get("source_actor_id", "")),
		})
	explored.clear()
	for k in d.get("explored", []):
		explored[str(k)] = true

	# Restore active party list cleanly.
	active_party_ids.clear()
	for id in d.get("active_party_ids", []):
		var sid := str(id)
		var u: Variant = find_actor_by_id(sid)
		if u != null and not u.call("is_dead") and active_party_ids.size() < 3:
			active_party_ids.append(sid)
			u.set("active_party", true)
			u.set("team", "squad")
	for u in actors:
		if not active_party_ids.has(str(u.get("persistent_id"))):
			u.set("active_party", false)
		u.set("order_attack_target", null)
		u.set("has_move_order", false)
		u.set("path_points", PackedVector2Array())
		u.set("carried_actor", null)
		u.set("carried_by", null)
		if u.get("collision_layer") != 0 and not u.call("is_dead"):
			u.set("collision_layer", 2)
			u.set("collision_mask", 1)

	selected_unit_id = str(d.get("active_unit_id", ""))
	if not active_party_ids.has(selected_unit_id) and not active_party_ids.is_empty():
		selected_unit_id = str(active_party_ids[0])
	camera_target = get_hero_position()
	_update_explored()
	return true
