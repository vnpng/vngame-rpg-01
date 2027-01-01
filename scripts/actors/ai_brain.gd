class_name AIBrain
extends RefCounted

const CombatScript = preload("res://scripts/core/combat_resolver.gd")

static func step(u: Variant, world: Variant, dt: float) -> void:
	u.set("desired_velocity", Vector2.ZERO)
	u.set("state_time", float(u.get("state_time")) + dt)
	u.set("repath_timer", maxf(0.0, float(u.get("repath_timer")) - dt))
	if u.call("is_dead"):
		u.set("ai_state", "dead")
		return
	if u.call("is_downed"):
		u.set("ai_state", "downed")
		return
	elif str(u.get("ai_state")) == "downed":
		u.set("ai_state", "idle")
		u.set("state_time", 0.0)
	if float(u.get("stun_timer")) > 0.0:
		u.set("ai_state", "stunned")
		return

	var role := str(u.get("role"))
	var team := str(u.get("team"))
	if team == "squad" and not bool(u.get("active_party")):
		_stand_at_home(u, world, dt)
		return
	if role in ["merchant", "doctor"] or (role == "recruitable" and not bool(u.get("recruited"))):
		_idle_civilian(u, world, dt)
		return

	_sense(u, world, dt)
	if team == "squad":
		_step_squad(u, world, dt)
	else:
		_step_enemy(u, world, dt)

static func _sense(u: Variant, world: Variant, dt: float) -> void:
	u.set("lost_target_timer", float(u.get("lost_target_timer")) + dt)
	u.set("alert_timer", maxf(0.0, float(u.get("alert_timer")) - dt))
	if float(u.get("alert_timer")) <= 0.0:
		u.set("has_heard_pos", false)
	u.set("sense_timer", float(u.get("sense_timer")) - dt)
	if float(u.get("sense_timer")) > 0.0:
		return
	u.set("sense_timer", 0.2 + float(absi(str(u.get("persistent_id")).hash()) % 7) * 0.013)

	var best: Variant = null
	var best_d2 := INF
	var sight_base := float(u.get("sight")) * float(world.call("enemy_sight_mult_for", u)) * float(u.body.modifiers().get("sight_mult", 1.0))
	for other in world.get("actors"):
		if other == null or not is_instance_valid(other) or not world.call("is_hostile", u, other):
			continue
		if other.call("is_dead") or other.call("is_downed"):
			continue
		var dpos: Vector2 = (other.get("position") as Vector2) - (u.get("position") as Vector2)
		var d2 := dpos.length_squared()
		var max_sight := sight_base
		if bool(other.get("stealth")) and sqrt(d2) > 160.0:
			max_sight *= 0.62
		if d2 > max_sight * max_sight or d2 >= best_d2:
			continue
		# Field of view: 240 deg cone, close proximity 360 deg awareness; squad allies have 360 awareness.
		if str(u.get("team")) != "squad" and sqrt(d2) > 120.0:
			var forward := Vector2(cos(float(u.get("aim_angle"))), sin(float(u.get("aim_angle"))))
			if forward.dot(dpos.normalized()) < -0.5:
				continue
		if not bool(world.call("has_line_of_sight", u.get("position"), other.get("position"))):
			continue
		best = other
		best_d2 = d2
	u.set("visible_enemy", best)
	if best != null:
		u.set("last_known_target_pos", best.get("position"))
		u.set("lost_target_timer", 0.0)
		u.set("ai_target", best)

static func _step_squad(u: Variant, world: Variant, dt: float) -> void:
	# Opportunistic target for self-defense (never chase randomly across map without explicit order).
	var auto_target: Variant = u.get("visible_enemy")
	if auto_target != null and (not is_instance_valid(auto_target) or auto_target.call("is_dead")):
		auto_target = null

	# Player-ordered individual movement overrides following.
	if bool(u.get("has_move_order")):
		_drive_toward(u, world, u.get("move_target"), dt, 12.0, true)
		if auto_target != null:
			_try_shoot_if_ready(u, world, auto_target, true)
		return

	# Explicit attack target from player command.
	var explicit_target: Variant = u.get("order_attack_target")
	if explicit_target != null and (not is_instance_valid(explicit_target) or explicit_target.call("is_dead") or explicit_target.call("is_downed")):
		u.set("order_attack_target", null)
		explicit_target = null
	if explicit_target != null:
		_engage_target(u, world, explicit_target, dt, true)
		return

	# Selected unit stands ground for direct WASD input; companions follow leader.
	var leader_id := str(world.get("selected_unit_id"))
	if str(u.get("persistent_id")) == leader_id:
		if auto_target != null:
			_try_shoot_if_ready(u, world, auto_target, false)
		return

	if bool(u.get("hold_position")):
		if auto_target != null:
			_try_shoot_if_ready(u, world, auto_target, false)
		return

	# Companion engages enemies close to the leader, otherwise keeps formation.
	var leader: Variant = world.call("find_actor_by_id", leader_id)
	if auto_target != null:
		var close_enough := true
		if leader != null and is_instance_valid(leader):
			close_enough = (auto_target.get("position") as Vector2).distance_to(leader.get("position")) < 560.0
		if close_enough:
			_engage_target(u, world, auto_target, dt, false)
			return

	if leader != null and is_instance_valid(leader) and leader != u:
		var idx := maxi(1, int(u.get("bench_index")))
		var angle := 2.3 + float(idx - 1) * 1.25
		var offset := Vector2(cos(angle), sin(angle)) * 74.0
		var slot_pos := (leader.get("position") as Vector2) + offset
		if u.get("position").distance_to(slot_pos) > 62.0:
			_drive_toward(u, world, slot_pos, dt, 48.0, false)
		elif auto_target != null:
			_try_shoot_if_ready(u, world, auto_target, false)
		return
	_stand_at_home(u, world, dt)

static func _step_enemy(u: Variant, world: Variant, dt: float) -> void:
	# Enemies never enter the Stitching Station safe zone.
	if bool(world.call("in_safe_zone", u.get("position"))):
		_return_home(u, world, dt)
		return

	var meta_target: Variant = u.get("ai_target")
	if meta_target != null and (not is_instance_valid(meta_target) or meta_target.call("is_dead") or meta_target.call("is_downed")):
		meta_target = null
		u.set("ai_target", null)
	var vis_target: Variant = u.get("visible_enemy")
	if vis_target != null and not meta_target_is_valid(meta_target):
		meta_target = vis_target
		u.set("ai_target", meta_target)

	# Safe zone: never chase a target inside Stitching Station.
	if meta_target != null and bool(world.call("in_safe_zone", meta_target.get("position"))):
		meta_target = null
		u.set("ai_target", null)
		u.set("visible_enemy", null)

	# Flee when badly maimed (unless fearless archetype).
	var mods: Dictionary = u.body.modifiers()
	var torso_ratio := 1.0 if u.body.is_empty("torso") else float(u.body.get_part("torso")["hp"]) / maxf(1.0, float(u.body.get_part("torso")["max_hp"]))
	var want_flee: bool = bool(u.get("can_flee")) and (u.body.is_destroyed("head") or int(mods.get("arm_count", 0)) == 0 or torso_ratio < 0.18)
	if str(u.get("ai_state")) == "flee":
		u.set("flee_timer", float(u.get("flee_timer")) - dt)
		if float(u.get("flee_timer")) <= 0.0 or float(u.get("state_time")) > 8.0:
			u.set("ai_state", "return")
			u.set("state_time", 0.0)
		else:
			var threat: Variant = meta_target if meta_target != null else vis_target
			var away := Vector2(cos(float(u.get("aim_angle")) + PI), sin(float(u.get("aim_angle")) + PI))
			if threat != null:
				away = ((u.get("position") as Vector2) - (threat.get("position") as Vector2)).normalized()
			var flee_goal := (u.get("position") as Vector2) + away * 220.0
			_drive_toward(u, world, flee_goal, dt, 10.0, false)
			return
	elif want_flee:
		u.set("ai_state", "flee")
		u.set("state_time", 0.0)
		u.set("flee_timer", 6.0)
		return

	if meta_target != null:
		var target_pos: Vector2 = meta_target.get("position")
		if float(u.get("lost_target_timer")) > 4.5 and vis_target == null:
			u.set("last_known_target_pos", target_pos)
			u.set("ai_state", "search")
			u.set("ai_target", null)
			_drive_toward(u, world, target_pos, dt, 35.0, false)
			return
		_engage_target(u, world, meta_target, dt, false)
		return

	if bool(u.get("has_heard_pos")) and float(u.get("alert_timer")) > 0.0:
		_drive_toward(u, world, u.get("heard_pos"), dt, 32.0, false)
		return
	if str(u.get("ai_state")) == "search" and float(u.get("state_time")) < 6.0:
		_drive_toward(u, world, u.get("last_known_target_pos"), dt, 35.0, false)
		return
	_return_home(u, world, dt)

static func meta_target_is_valid(t: Variant) -> bool:
	return t != null and is_instance_valid(t) and not t.call("is_dead") and not t.call("is_downed")

static func _engage_target(u: Variant, world: Variant, target: Variant, dt: float, chase_far: bool) -> void:
	if target == null or not is_instance_valid(target) or target.call("is_dead"):
		u.set("desired_velocity", Vector2.ZERO)
		return
	var pos: Vector2 = u.get("position")
	var tpos: Vector2 = target.get("position")
	var dist := pos.distance_to(tpos)
	var w: Dictionary = u.combat_weapon()
	var der: Dictionary = u.derive_now()
	var eff_range := CombatScript.effective_max_range(w, der)
	var category := str(w.get("category", "melee"))
	var los := bool(world.call("has_line_of_sight", pos, tpos))
	u.set("aim_angle", (tpos - pos).angle())

	var preferred_style := str(u.get("ai_style"))
	if str(u.get("ai_style")) == "boss" and u.body.modifiers()["arm_count"] == 0:
		# Disarmed boss relies on shock rings; slowly stalks target.
		category = "melee"
		eff_range = 120.0

	if category == "melee":
		if dist <= eff_range * 0.92 and los:
			u.set("ai_state", "attack")
			u.set("desired_velocity", Vector2.ZERO)
			world.call("try_attack", u, target)
		else:
			u.set("ai_state", "chase")
			_drive_toward(u, world, tpos, dt, eff_range * 0.75, true)
		return

	# Ranged engagement with kiting band.
	if dist <= eff_range * 0.85 and los:
		u.set("ai_state", "attack")
		u.set("desired_velocity", Vector2.ZERO)
		if dist < eff_range * 0.24 and preferred_style in ["sniper", "support", "gunner"]:
			var back := (pos - tpos).normalized() * 0.65
			u.set("desired_velocity", back * float(der.get("move_speed", 150.0)))
		world.call("try_attack", u, target)
	else:
		u.set("ai_state", "chase")
		if chase_far or not bool(u.get("hold_position")):
			_drive_toward(u, world, tpos, dt, eff_range * 0.72, true)
		u.set("desired_velocity", (u.get("desired_velocity") as Vector2) * (0.5 if not chase_far else 1.0))
		# Opportunistic shot if still has a sliver of angle/range.

static func _try_shoot_if_ready(u: Variant, world: Variant, target: Variant, allow_move_aim: bool) -> void:
	if target == null or not is_instance_valid(target) or target.call("is_dead") or target.call("is_downed"):
		return
	var pos: Vector2 = u.get("position")
	var tpos: Vector2 = target.get("position")
	var dist := pos.distance_to(tpos)
	var w: Dictionary = u.combat_weapon()
	var der: Dictionary = u.derive_now()
	var eff_range := CombatScript.effective_max_range(w, der)
	if dist <= eff_range and bool(world.call("has_line_of_sight", pos, tpos)):
		if not allow_move_aim:
			u.set("desired_velocity", Vector2.ZERO)
		u.set("aim_angle", (tpos - pos).angle())
		world.call("try_attack", u, target)

static func _drive_toward(u: Variant, world: Variant, goal: Vector2, dt: float, stop_dist: float, priority_path: bool) -> void:
	var pos: Vector2 = u.get("position")
	if pos.distance_to(goal) <= stop_dist:
		u.set("desired_velocity", Vector2.ZERO)
		return
	var path: PackedVector2Array = u.get("path_points")
	var idx := int(u.get("path_index"))
	var cached_goal: Vector2 = u.get("path_goal")
	var need_new: bool = path.is_empty() or idx >= path.size() or cached_goal.distance_to(goal) > 110.0
	if need_new and float(u.get("repath_timer")) <= 0.0:
		var p: PackedVector2Array = world.call("compute_path_for", u, goal, priority_path)
		if not p.is_empty():
			u.set("path_points", p)
			u.set("path_index", 0)
			path = p
			idx = 0
			u.set("path_goal", goal)
		u.set("repath_timer", 0.45 + float(absi(str(u.get("persistent_id")).hash()) % 9) * 0.035)
	elif need_new and path.is_empty():
		# Waiting for path budget: steer directly only if straight segment is clear.
		if bool(world.call("has_line_of_sight", pos, goal)):
			u.set("desired_velocity", (goal - pos).normalized() * float(u.derive_now().get("move_speed", 150.0)))
		return

	while idx < path.size() and pos.distance_to(path[idx]) < maxf(24.0, float(u.derive_now().get("move_speed", 150.0)) * dt * 2.2):
		idx += 1
	u.set("path_index", idx)
	var target_point := goal
	if idx < path.size():
		target_point = path[idx]
	var delta_pos := target_point - pos
	if delta_pos.length() < 1.0:
		u.set("desired_velocity", Vector2.ZERO)
		return
	var dir := delta_pos.normalized()
	var speed := float(u.derive_now().get("move_speed", 150.0))
	if bool(u.get("stealth")):
		speed *= 0.72
	if u.get("carried_actor") != null:
		speed *= 0.72
	if str(u.get("ai_style")) == "boss" and int(u.get("boss_phase")) >= 2 and not u.body.is_downed():
		speed *= 1.18
	u.set("desired_velocity", dir * speed)
	if not bool(u.get("has_move_order")) and str(u.get("ai_state")) not in ["attack"]:
		u.set("aim_angle", dir.angle())

static func _stand_at_home(u: Variant, _world: Variant, _dt: float) -> void:
	u.set("desired_velocity", Vector2.ZERO)

static func _idle_civilian(u: Variant, _world: Variant, dt: float) -> void:
	# Gentle idle breathing movement only; stay within small radius of spawn spot.
	var home: Vector2 = u.get("home_pos")
	if u.get("position").distance_to(home) > 55.0:
		u.set("desired_velocity", (home - u.get("position")).normalized() * 50.0)
		return
	u.set("desired_velocity", Vector2.ZERO)

static func _return_home(u: Variant, world: Variant, dt: float) -> void:
	u.set("ai_state", "return")
	if (u.get("position") as Vector2).distance_to(u.get("home_pos")) > 48.0:
		_drive_toward(u, world, u.get("home_pos"), dt, 28.0, false)
	else:
		# Guard scan while standing at post: slowly sweep facing so flank approaches get noticed.
		u.set("desired_velocity", Vector2.ZERO)
		u.set("aim_angle", float(u.get("aim_angle")) + dt * 0.95)
