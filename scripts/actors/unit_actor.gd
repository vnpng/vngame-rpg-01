class_name UnitActor
extends CharacterBody2D

signal order_changed
signal weapon_changed
signal carry_changed

const GameDataScript = preload("res://scripts/core/game_data.gd")
const BodyScript = preload("res://scripts/core/body_component.gd")
const InvScript = preload("res://scripts/core/inventory_component.gd")
const StatsScript = preload("res://scripts/core/stats_component.gd")
const CombatScript = preload("res://scripts/core/combat_resolver.gd")

var body: Node
var inventory: Node
var stats: Node
var collision_shape: CollisionShape2D
var visual: Node2D

var persistent_id: String = ""
var archetype_id: String = ""
var display_name: String = "角色"
var team: String = "squad"
var faction_label: String = ""
var role: String = "combat"
var ai_style: String = "melee"
var base_speed: float = 168.0
var sight: float = 500.0
var target_bias: Dictionary = {}
var can_flee: bool = true
var scale_factor: float = 1.0
var accent_color: Color = Color(0.31, 0.82, 0.77)
var xp_value: int = 25
var loot_tier: int = 1

var equipped_weapon: Dictionary = {}
var ammo_loaded: int = 0
var reload_timer: float = 0.0
var attack_cooldown: float = 0.0
var stun_timer: float = 0.0
var hit_flash: float = 0.0
var muzzle_flash: float = 0.0
var pulse_cooldown: float = 0.0

var preferred_slot: String = "auto"
var order_attack_target: Variant = null
var move_target: Vector2 = Vector2.ZERO
var has_move_order: bool = false
var path_points: PackedVector2Array = PackedVector2Array()
var path_index: int = 0
var queued_waypoints: Array = []

var ai_state: String = "idle"
var state_time: float = 0.0
var sense_timer: float = 0.0
var visible_enemy: Variant = null
var last_known_target_pos: Vector2 = Vector2.ZERO
var heard_pos: Vector2 = Vector2.ZERO
var has_heard_pos: bool = false
var alert_timer: float = 0.0
var repath_timer: float = 0.0
var home_pos: Vector2 = Vector2.ZERO
var patrol_target: Vector2 = Vector2.ZERO
var patrol_pause: float = 0.0
var lost_target_timer: float = 0.0
var flee_timer: float = 0.0
var stuck_timer: float = 0.0
var last_progress_pos: Vector2 = Vector2.ZERO
var heal_support_cd: float = 0.0
var alarm_called: bool = false
var boss_phase: int = 1
var boss_ring_cd: float = 5.0
var boss_repair_cd: float = 11.0

var stealth: bool = false
var hold_position: bool = false
var recruited: bool = false
var active_party: bool = false
var bench_index: int = 0
var demo_actor: bool = false

var carried_actor: Variant = null
var carried_by: Variant = null
var walk_phase: float = 0.0
var aim_angle: float = 0.0
var desired_velocity: Vector2 = Vector2.ZERO
var ai_target: Variant = null
var path_goal: Vector2 = Vector2(-99999, -99999)
var _signals_bound: bool = false

func _init() -> void:
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	collision_layer = 2
	collision_mask = 1
	z_index = 10

	body = BodyScript.new()
	body.name = "Body"
	add_child(body)
	inventory = InvScript.new()
	inventory.name = "Inventory"
	add_child(inventory)
	stats = StatsScript.new()
	stats.name = "Stats"
	add_child(stats)

	collision_shape = CollisionShape2D.new()
	collision_shape.name = "CollisionShape2D"
	var circle := CircleShape2D.new()
	circle.radius = 17.0
	collision_shape.shape = circle
	collision_shape.position = Vector2(0, 4)
	add_child(collision_shape)

func _ready() -> void:
	_ensure_visual()

func _ensure_visual() -> void:
	if visual != null and is_instance_valid(visual):
		return
	if ResourceLoader.exists("res://scripts/actors/unit_visual.gd"):
		var vs = load("res://scripts/actors/unit_visual.gd")
		visual = vs.new()
		visual.name = "UnitVisual"
		visual.set("unit", self)
		var pw := get_parent()
		visual.set("world_ref", pw.get_parent() if pw != null else null)
		add_child(visual)

func setup_from_archetype(arch_id: String, pid: String, options: Dictionary = {}) -> void:
	GameDataScript.ensure_loaded()
	archetype_id = arch_id
	persistent_id = pid
	var arch := GameDataScript.archetype(arch_id)
	if arch.is_empty():
		arch = GameDataScript.archetype("scavenger")
	display_name = str(options.get("name", arch.get("name", "荒原人")))
	team = str(options.get("team", arch.get("team", "bandit")))
	faction_label = str(arch.get("faction_label", ""))
	role = str(options.get("role", arch.get("role", "combat")))
	ai_style = str(arch.get("ai_style", "melee"))
	sight = float(arch.get("sight", 500.0))
	target_bias = (arch.get("target_bias", {}) as Dictionary).duplicate(true)
	can_flee = bool(arch.get("can_flee", true))
	scale_factor = float(options.get("scale", arch.get("scale", 1.0)))
	var ac: Array = arch.get("accent_color", [0.8, 0.4, 0.3])
	accent_color = Color(float(ac[0]), float(ac[1]), float(ac[2]), 1.0)
	xp_value = int(arch.get("xp", 25))
	loot_tier = int(arch.get("loot_tier", 1))
	base_speed = 168.0 * (0.95 + float(arch.get("attrs", {}).get("agility", 5)) * 0.01)

	var overrides: Dictionary = (options.get("body_overrides", {}) as Dictionary).duplicate(true)
	if arch_id == "boss":
		overrides["torso"] = {"max_hp": 360.0, "hp": 360.0, "armor_add": -4.0}
		overrides["head"] = {"max_hp": 147.0, "hp": 147.0}
		overrides["left_arm"] = {"max_hp": 140.0, "hp": 140.0}
		overrides["right_arm"] = {"max_hp": 140.0, "hp": 140.0}
		overrides["left_leg"] = {"max_hp": 135.0, "hp": 135.0}
		overrides["right_leg"] = {"max_hp": 135.0, "hp": 135.0}
	body.call("setup", arch.get("body", {}), overrides)
	body.set("has_capacitor", bool(arch.get("has_capacitor", true)))
	if arch_id == "boss":
		body.set("shock_rate_mult", 0.25)
	stats.call("setup_from_template", arch)
	inventory.call("deserialize", [])
	var inv: Dictionary = arch.get("inventory", {})
	for id in inv:
		inventory.call("add_item", str(id), int(inv[id]))

	equipped_weapon = GameDataScript.make_item_entry(str(arch.get("weapon", "fists")), 1)
	if equipped_weapon.get("id", "") == "fists" and arch.get("weapon", "fists") == "fists":
		equipped_weapon = {}
	ammo_loaded = 0
	reload_timer = 0.0
	attack_cooldown = 0.0
	stun_timer = 0.0
	pulse_cooldown = 0.0
	preferred_slot = "auto"
	var w := current_weapon()
	if str(w.get("category", "melee")) == "ranged" and int(w.get("mag_size", 0)) > 0:
		var take := mini(int(w["mag_size"]), int(inventory.count_id("ammo")))
		if take > 0:
			inventory.remove_item(str(w.get("ammo_id", "ammo")), take)
		ammo_loaded = take

	var spawn_pos: Vector2 = options.get("pos", position)
	position = spawn_pos
	home_pos = spawn_pos
	patrol_target = spawn_pos
	last_progress_pos = spawn_pos
	if collision_shape != null and collision_shape.shape is CircleShape2D:
		(collision_shape.shape as CircleShape2D).radius = 17.0 * scale_factor
	recruited = bool(options.get("recruited", team == "squad"))
	active_party = bool(options.get("active_party", false))
	ai_state = "idle"
	state_time = 0.0
	_bind_signals()
	_ensure_visual()
	queue_redraw_all()

func queue_redraw_all() -> void:
	if visual != null and visual.has_method("queue_redraw"):
		visual.queue_redraw()

func _bind_signals() -> void:
	if _signals_bound:
		return
	_signals_bound = true
	body.connect("downed_changed", Callable(self, "_on_downed_changed"))
	body.connect("body_event", Callable(self, "_on_body_event"))

func is_downed() -> bool:
	return bool(body.call("is_downed"))

func is_dead() -> bool:
	return bool(body.call("is_dead"))

func current_weapon() -> Dictionary:
	if equipped_weapon.is_empty():
		return GameDataScript.weapon_def("fists")
	return GameDataScript.weapon_def(str(equipped_weapon.get("id", "fists")))

func combat_weapon() -> Dictionary:
	# Boss relies on its two arms for the heavy rivet cannon; losing them degrades to arc counterfire.
	if archetype_id == "boss":
		var bm: Dictionary = body.call("modifiers")
		if int(bm.get("arm_count", 0)) < 2:
			var w: Dictionary = GameDataScript.weapon_def("arc_gun").duplicate(true)
			w["name"] = "监工电弧反击"
			w["damage"] = 19.0
			w["infinite_ammo"] = true
			w["ammo_per_shot"] = 0
			w["cooldown"] = 1.05
			w["range"] = 330.0
			return w
	return current_weapon()

func has_ammo_for_current() -> bool:
	var w := combat_weapon()
	if str(w.get("category", "melee")) == "melee" or bool(w.get("infinite_ammo", false)):
		return true
	return ammo_loaded > 0 or int(inventory.count_id("ammo")) > 0

func start_reload() -> bool:
	var w := current_weapon()
	if str(w.get("category", "melee")) != "ranged" or bool(w.get("infinite_ammo", false)) or int(w.get("mag_size", 0)) <= 0:
		return false
	if reload_timer > 0.0 or ammo_loaded >= int(w["mag_size"]):
		return false
	if int(inventory.count_id("ammo")) <= 0:
		return false
	reload_timer = float(w.get("reload_time", 1.3))
	return true

func tick_combat_timers(dt: float) -> void:
	if dt <= 0.0:
		return
	attack_cooldown = maxf(0.0, attack_cooldown - dt)
	stun_timer = maxf(0.0, stun_timer - dt)
	pulse_cooldown = maxf(0.0, pulse_cooldown - dt)
	hit_flash = maxf(0.0, hit_flash - dt)
	muzzle_flash = maxf(0.0, muzzle_flash - dt)
	if stats != null:
		stats.tick_status(dt)
	if reload_timer > 0.0 and not is_downed() and not is_dead() and stun_timer <= 0.0:
		reload_timer -= dt
		if reload_timer <= 0.0:
			_finish_reload()

func _finish_reload() -> void:
	var w := current_weapon()
	var need := maxi(0, int(w.get("mag_size", 0)) - ammo_loaded)
	var have := int(inventory.count_id("ammo"))
	var take := mini(need, have)
	if take > 0:
		inventory.remove_item(str(w.get("ammo_id", "ammo")), take)
		ammo_loaded += take
	reload_timer = 0.0

func prepare_shot() -> Dictionary:
	if is_dead() or is_downed() or int(body.modifiers().get("arm_count", 0)) <= 0:
		return {"can_fire": false, "reason": "身体无法持枪攻击", "use_fallback_melee": false, "weapon": GameDataScript.weapon_def("fists"), "ammo_spent": 0}
	var w := combat_weapon()
	if str(w.get("category", "melee")) == "ranged" and not bool(w.get("infinite_ammo", false)):
		if ammo_loaded <= 0:
			if start_reload():
				return {"can_fire": false, "reload_started": true, "reason": "换弹中", "use_fallback_melee": false, "weapon": w, "ammo_spent": 0}
			var fists := GameDataScript.weapon_def("fists")
			return {"can_fire": true, "reload_started": false, "use_fallback_melee": true, "weapon": fists, "ammo_spent": 0, "message": "弹药耗尽，改用枪托近战"}
		var spend := mini(int(w.get("ammo_per_shot", 1)), ammo_loaded)
		ammo_loaded -= spend
		if ammo_loaded <= 0:
			start_reload()
		return {"can_fire": true, "use_fallback_melee": false, "weapon": w, "ammo_spent": spend}
	return {"can_fire": true, "use_fallback_melee": false, "weapon": w, "ammo_spent": 0}

func equip_weapon_from_inventory(uid: String) -> bool:
	var e: Dictionary = inventory.call("find_entry", uid)
	if e.is_empty() or GameDataScript.item_kind(str(e["id"])) != "weapon":
		return false
	var taken: Dictionary = inventory.call("take_entry", uid)
	_unload_mag_to_inventory()
	if not equipped_weapon.is_empty():
		inventory.call("insert_entry", equipped_weapon.duplicate(true))
	equipped_weapon = taken
	reload_timer = 0.0
	attack_cooldown = maxf(attack_cooldown, 0.2)
	start_reload()
	emit_signal("weapon_changed")
	return true

func unequip_weapon() -> bool:
	if equipped_weapon.is_empty():
		return false
	_unload_mag_to_inventory()
	inventory.call("insert_entry", equipped_weapon.duplicate(true))
	equipped_weapon = {}
	ammo_loaded = 0
	reload_timer = 0.0
	emit_signal("weapon_changed")
	return true

func _unload_mag_to_inventory() -> void:
	if ammo_loaded > 0:
		inventory.call("add_item", "ammo", ammo_loaded)
	ammo_loaded = 0

func try_start_pulse() -> bool:
	if pulse_cooldown > 0.0 or is_downed() or is_dead():
		return false
	GameDataScript.ensure_loaded()
	pulse_cooldown = float(GameDataScript.balance.get("pulse_cooldown", 10.0))
	return true

func start_carry(other: Variant) -> bool:
	if other == null or other == self or carried_actor != null:
		return false
	if is_downed() or is_dead() or not other.has_method("is_downed") or not other.is_downed() or other.is_dead():
		return false
	if other.get("carried_by") != null:
		return false
	if position.distance_to(other.position) > 75.0:
		return false
	carried_actor = other
	other.set("carried_by", self)
	other.set("has_move_order", false)
	other.set("path_points", PackedVector2Array())
	other.set("collision_layer", 0)
	sync_carried_position()
	emit_signal("carry_changed")
	return true

func stop_carry() -> bool:
	if carried_actor == null:
		return false
	var other = carried_actor
	carried_actor = null
	if is_instance_valid(other):
		other.set("carried_by", null)
		other.set("collision_layer", 2)
		other.set("position", position + Vector2(34, 10))
	emit_signal("carry_changed")
	return true

func sync_carried_position() -> void:
	if carried_actor != null and is_instance_valid(carried_actor):
		carried_actor.position = position + Vector2(0, -12)

func derive_now() -> Dictionary:
	var w := combat_weapon()
	var total_w := float(inventory.call("total_weight")) + float(w.get("weight", 0.0))
	if carried_actor != null:
		total_w += 22.0
	return stats.call("derive", body, w, total_w, has_ammo_for_current(), base_speed)

func _on_downed_changed(downed: bool) -> void:
	if downed and carried_actor != null:
		stop_carry()
	if downed:
		has_move_order = false
		path_points.clear()

func _on_body_event(kind: String, _slot: String, _text: String) -> void:
	if kind == "emergency_protocol":
		emit_signal("order_changed")

func serialize_actor() -> Dictionary:
	return {
		"persistent_id": persistent_id,
		"archetype_id": archetype_id,
		"name": display_name,
		"pos": [position.x, position.y],
		"facing": aim_angle,
		"team": team,
		"role": role,
		"body": body.serialize(),
		"inventory": inventory.serialize(),
		"equipped_weapon": equipped_weapon.duplicate(true),
		"ammo_loaded": ammo_loaded,
		"stats": stats.serialize(),
		"recruited": recruited,
		"active_party": active_party,
		"home_pos": [home_pos.x, home_pos.y],
		"ai_state": ai_state,
		"stealth": stealth,
		"hold_position": hold_position,
		"pulse_cooldown": pulse_cooldown,
		"preferred_slot": preferred_slot,
		"scale": scale_factor,
	}

func deserialize_actor(data: Dictionary) -> void:
	persistent_id = str(data.get("persistent_id", persistent_id))
	archetype_id = str(data.get("archetype_id", archetype_id))
	setup_from_archetype(archetype_id, persistent_id, {"pos": Vector2(float(data.get("pos", [0.0, 0.0])[0]), float(data.get("pos", [0.0, 0.0])[1])), "scale": data.get("scale", scale_factor), "team": data.get("team", team)})
	display_name = str(data.get("name", display_name))
	team = str(data.get("team", team))
	role = str(data.get("role", role))
	body.call("deserialize", data.get("body", {}))
	inventory.call("deserialize", data.get("inventory", []))
	stats.call("deserialize", data.get("stats", {}))
	equipped_weapon = (data.get("equipped_weapon", {}) as Dictionary).duplicate(true)
	ammo_loaded = maxi(0, int(data.get("ammo_loaded", 0)))
	home_pos = Vector2(float(data.get("home_pos", [position.x, position.y])[0]), float(data.get("home_pos", [position.x, position.y])[1]))
	ai_state = str(data.get("ai_state", "idle"))
	stealth = bool(data.get("stealth", false))
	hold_position = bool(data.get("hold_position", false))
	pulse_cooldown = maxf(0.0, float(data.get("pulse_cooldown", 0.0)))
	preferred_slot = str(data.get("preferred_slot", "auto"))
	recruited = bool(data.get("recruited", team == "squad"))
	active_party = bool(data.get("active_party", false))
	ai_target = null
	order_attack_target = null
	path_points = PackedVector2Array()
	if is_dead():
		collision_layer = 0
