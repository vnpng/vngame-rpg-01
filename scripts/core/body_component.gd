class_name BodyComponent
extends Node

signal part_changed(slot: String)
signal part_damaged(slot: String, amount: float, detached: bool)
signal part_destroyed(slot: String)
signal part_detached(slot: String, detached_part: Dictionary)
signal downed_changed(is_downed: bool)
signal core_changed(current: float, maximum: float)
signal actor_died
signal body_event(kind: String, slot: String, text: String)

const GameDataScript = preload("res://scripts/core/game_data.gd")

const SLOTS: Array[String] = ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg", "core"]
const SEVERABLE: Array[String] = ["head", "left_arm", "right_arm", "left_leg", "right_leg"]

var parts: Dictionary = {}
var has_capacitor: bool = true
var shock_rate_mult: float = 1.0
var emergency_cooldown: float = 0.0

var _collapse_timer: float = 0.0
var _dead_emitted: bool = false
var _last_downed: bool = false

func setup(template_ids: Dictionary, overrides: Dictionary = {}) -> void:
	parts.clear()
	for slot in SLOTS:
		var id := str(template_ids.get(slot, "part_flesh_" + slot))
		var def := GameDataScript.part_def(id)
		if def.is_empty() or str(def.get("slot", "")) != slot:
			id = "part_flesh_" + slot
			def = GameDataScript.part_def(id)
		var mhp := float(def.get("max_hp", 50.0))
		var ov: Dictionary = overrides.get(slot, {}) as Dictionary
		mhp = float(ov.get("max_hp", mhp))
		var hp := clampf(float(ov.get("hp", mhp)), 0.0, mhp)
		parts[slot] = {
			"id": id,
			"hp": hp,
			"max_hp": mhp,
			"bleed": 0.0,
			"armor_add": float(ov.get("armor_add", 0.0)),
		}
	emergency_cooldown = 0.0
	_collapse_timer = 0.0
	_dead_emitted = is_dead()
	_last_downed = is_downed()

func get_part(slot: String) -> Dictionary:
	return parts.get(slot, {})

func has_part(slot: String) -> bool:
	return parts.has(slot) and (parts[slot] as Dictionary).size() > 0

func is_empty(slot: String) -> bool:
	return not has_part(slot)

func is_destroyed(slot: String) -> bool:
	if not has_part(slot):
		return true
	return float((parts[slot] as Dictionary).get("hp", 0.0)) <= 0.0

func is_downed() -> bool:
	return is_destroyed("torso")

func is_dead() -> bool:
	return is_destroyed("core")

func slot_info(slot: String) -> Dictionary:
	if not has_part(slot):
		return {
			"slot": slot,
			"empty": true,
			"destroyed": true,
			"name": "已缺失",
			"hp": 0.0,
			"max_hp": 0.0,
			"armor": 0.0,
			"material": "",
			"tier": 0,
			"weight": 0.0,
			"mods": {},
			"bleed": 0.0,
			"ratio": 0.0,
			"id": "",
		}
	var p: Dictionary = parts[slot]
	var def := GameDataScript.part_def(str(p["id"]))
	var mhp := maxf(1.0, float(p["max_hp"]))
	var info := def.duplicate(true)
	info["slot"] = slot
	info["id"] = p["id"]
	info["hp"] = float(p["hp"])
	info["max_hp"] = mhp
	info["bleed"] = float(p.get("bleed", 0.0))
	info["armor"] = float(def.get("armor", 0.0)) + float(p.get("armor_add", 0.0))
	info["empty"] = false
	info["destroyed"] = info["hp"] <= 0.0
	info["ratio"] = clampf(float(p["hp"]) / mhp, 0.0, 1.0)
	return info

func install_part(slot: String, item_entry: Dictionary) -> void:
	if not SLOTS.has(slot) or item_entry.is_empty():
		return
	var id := str(item_entry.get("id", ""))
	var def := GameDataScript.part_def(id)
	if def.is_empty() or str(def.get("slot", "")) != slot:
		return
	var mhp := float(item_entry.get("max_hp", def.get("max_hp", 50.0)))
	if mhp <= 0.0:
		mhp = float(def.get("max_hp", 50.0))
	parts[slot] = {
		"id": id,
		"hp": clampf(float(item_entry.get("hp", mhp)), 0.0, mhp),
		"max_hp": mhp,
		"bleed": 0.0,
		"armor_add": 0.0,
	}
	_emit_state_change(slot)
	if slot == "core" and float((parts[slot] as Dictionary)["hp"]) > 0.0:
		_dead_emitted = false

func detach_or_clear(slot: String) -> Dictionary:
	if not has_part(slot):
		return {}
	var old: Dictionary = (parts[slot] as Dictionary).duplicate(true)
	parts[slot] = {}
	_emit_state_change(slot)
	return old

func efficiency(slot: String) -> float:
	if is_destroyed(slot):
		return 0.0
	var p: Dictionary = parts[slot]
	return clampf(0.35 + 0.65 * (float(p["hp"]) / maxf(1.0, float(p["max_hp"]))), 0.0, 1.0)

func receive_hit(slot: String, raw_damage: float, penetration: float, kind: String, rng: RandomNumberGenerator, bleed_chance: float = -1.0) -> Dictionary:
	var result := {
		"slot": slot,
		"hit": false,
		"damage": 0,
		"destroyed_now": false,
		"detached": false,
		"detached_part": {},
		"bleed_added": 0.0,
		"short_circuit": false,
		"hp_after": 0.0,
		"core_exposed": is_downed(),
		"downed": is_downed(),
		"killed": is_dead(),
		"message": "",
	}
	if is_dead() or not SLOTS.has(slot):
		return result
	if is_empty(slot):
		result["message"] = "部件已缺失"
		return result
	var p: Dictionary = parts[slot]
	var info := slot_info(slot)
	var hp_before := float(p["hp"])
	var armor := maxf(0.0, float(info["armor"]) - penetration)
	var dmg_f := maxf(1.0, roundf(raw_damage * 120.0 / (120.0 + armor)))
	var damage := int(round(dmg_f))
	var overflow := maxf(0.0, float(damage) - hp_before)
	var mhp := float(p["max_hp"])
	var hp_after := maxf(0.0, hp_before - dmg_f)
	var destroyed_now := hp_before > 0.0 and hp_after <= 0.0
	var detached := false

	var material := str(info.get("material", "flesh"))
	if kind == "shock" and material != "flesh" and hp_after > 0.0 and rng.randf() < 0.25:
		result["short_circuit"] = true

	if destroyed_now:
		# Bleeding stops on a wrecked limb (sealed/cauterized stump); shock damage remains on torso rule.
		p["bleed"] = 0.0
		var do_sever := slot in SEVERABLE and overflow >= mhp * 0.28 and (kind == "slash" or damage >= 46)
		if do_sever:
			detached = true
			result["detached"] = true
			result["detached_part"] = {
				"id": p["id"],
				"hp": maxf(1.0, mhp * 0.15),
				"max_hp": mhp,
			}
			parts[slot] = {}
			emit_signal("part_detached", slot, (result["detached_part"] as Dictionary).duplicate(true))
		else:
			p["hp"] = 0.0
			result["destroyed_now"] = true
			emit_signal("part_destroyed", slot)
	else:
		p["hp"] = hp_after
		var chance := bleed_chance
		if chance < 0.0:
			chance = 0.28 if kind == "slash" else (0.14 if kind == "kinetic" else 0.04)
		if hp_after > 0.0 and rng.randf() < chance:
			var added := apply_bleed(slot, rng.randf_range(1.2, 2.4))
			result["bleed_added"] = added

	result["hit"] = true
	result["damage"] = damage
	result["hp_after"] = 0.0 if detached else float(p.get("hp", 0.0))
	result["core_exposed"] = is_downed()
	result["downed"] = is_downed()
	result["killed"] = is_dead()
	if detached:
		result["message"] = GameDataScript.SLOT_NAMES.get(slot, slot) + "断落！"
	elif destroyed_now:
		result["message"] = GameDataScript.SLOT_NAMES.get(slot, slot) + "损毁！"
	if slot == "core":
		emit_signal("core_changed", float(parts["core"].get("hp", 0.0)), float(parts["core"].get("max_hp", 1.0)))
	emit_signal("part_damaged", slot, float(damage), detached)
	_emit_state_change(slot)
	_check_death_signal()
	return result

func apply_bleed(slot: String, amount: float) -> float:
	if is_destroyed(slot) or amount <= 0.0:
		return 0.0
	var material := str(slot_info(slot).get("material", "flesh"))
	var mult := 1.0
	if material == "metal":
		mult = 0.08
	elif material == "synthetic":
		mult = 0.15
	var p: Dictionary = parts[slot]
	var before := float(p.get("bleed", 0.0))
	var after := clampf(before + amount * mult, 0.0, 8.0)
	p["bleed"] = after
	return after - before

func apply_environment(slot: String, amount: float) -> float:
	if is_destroyed(slot) or amount <= 0.0:
		return 0.0
	if str(slot_info(slot).get("material", "flesh")) != "flesh":
		return 0.0
	var p: Dictionary = parts[slot]
	var actual := minf(float(p["hp"]), amount)
	p["hp"] = maxf(0.0, float(p["hp"]) - amount)
	if float(p["hp"]) <= 0.0:
		p["bleed"] = 0.0
		emit_signal("part_destroyed", slot)
	_emit_state_change(slot)
	_check_death_signal()
	return actual

func tick(delta: float) -> void:
	if delta <= 0.0:
		return
	var steps := maxi(1, int(ceil(delta / 0.25)))
	var dt := delta / float(steps)
	for _i in range(steps):
		_tick_step(dt)
		if is_dead():
			return

func _tick_step(dt: float) -> void:
	emergency_cooldown = maxf(0.0, emergency_cooldown - dt)
	for slot in SLOTS:
		if is_destroyed(slot):
			continue
		var p: Dictionary = parts[slot]
		var bleed := float(p.get("bleed", 0.0))
		if bleed > 0.0:
			p["hp"] = maxf(0.0, float(p["hp"]) - bleed * 0.55 * dt)
			p["bleed"] = maxf(0.0, bleed - 0.03 * dt)
			if float(p["hp"]) <= 0.0:
				p["bleed"] = 0.0
				emit_signal("part_destroyed", slot)
			emit_signal("part_changed", slot)
	_emit_downed_transition()
	if is_downed() and not is_dead():
		_collapse_timer += dt
		var loss := 2.2 * shock_rate_mult * dt
		var core: Dictionary = parts.get("core", {})
		if not core.is_empty():
			core["hp"] = maxf(0.0, float(core["hp"]) - loss)
			emit_signal("core_changed", float(core["hp"]), float(core["max_hp"]))
		if is_dead():
			_check_death_signal()
			return
		if has_capacitor and emergency_cooldown <= 0.0 and _collapse_timer >= 10.0 and not is_empty("torso"):
			var torso: Dictionary = parts["torso"]
			torso["hp"] = float(torso["max_hp"]) * 0.15
			torso["bleed"] = 0.0
			_collapse_timer = 0.0
			emergency_cooldown = 90.0
			core["hp"] = maxf(1.0, float(core["hp"]) - 8.0)
			emit_signal("body_event", "emergency_protocol", "torso", "紧急维生协议启动：躯干封创完成")
			_emit_state_change("torso")
			emit_signal("core_changed", float(core["hp"]), float(core["max_hp"]))
	_emit_downed_transition()

func reduce_bleeding(amount: float) -> float:
	var total := 0.0
	for slot in SLOTS:
		if not has_part(slot):
			continue
		var p: Dictionary = parts[slot]
		var b := float(p.get("bleed", 0.0))
		var reduce := minf(b, amount)
		p["bleed"] = b - reduce
		total += reduce
		if reduce > 0.0:
			emit_signal("part_changed", slot)
	return total

func heal_part(slot: String, amount: float, allow_destroyed: bool) -> float:
	if not has_part(slot) or amount <= 0.0 or is_dead():
		return 0.0
	var p: Dictionary = parts[slot]
	var before := float(p["hp"])
	if before <= 0.0 and not allow_destroyed:
		return 0.0
	var after := minf(float(p["max_hp"]), before + amount)
	p["hp"] = after
	if after > 0.0 and before <= 0.0:
		p["bleed"] = 0.0
		emit_signal("part_changed", slot)
	_emit_state_change(slot)
	return after - before

func repair_full(slot: String) -> void:
	if not has_part(slot):
		return
	var p: Dictionary = parts[slot]
	p["hp"] = p["max_hp"]
	p["bleed"] = 0.0
	_emit_state_change(slot)

func modifiers() -> Dictionary:
	var arm_count := 0
	var arm_sum := 0.0
	var arm_best := 0.0
	for s in ["left_arm", "right_arm"]:
		var e := efficiency(s)
		if e > 0.0:
			arm_count += 1
			arm_sum += e
			arm_best = maxf(arm_best, e)
	var leg_count := 0
	var leg_sum := 0.0
	for s in ["left_leg", "right_leg"]:
		var e := efficiency(s)
		if e > 0.0:
			leg_count += 1
			leg_sum += e

	var base_move := 1.0
	var evasion_add := 0.0
	var accuracy_add := 0.0
	var sight_mult := 1.0
	if leg_count == 2:
		base_move = 0.80 + 0.20 * (leg_sum / 2.0)
	elif leg_count == 1:
		base_move = 0.55
		evasion_add -= 12.0
	else:
		base_move = 0.24
		evasion_add -= 24.0

	if is_destroyed("head"):
		accuracy_add -= 32.0
		sight_mult *= 0.45
		base_move *= 0.88
	elif has_part("head"):
		var hr := float((parts["head"] as Dictionary)["hp"]) / maxf(1.0, float((parts["head"] as Dictionary)["max_hp"]))
		if hr < 0.4:
			accuracy_add -= 10.0

	if arm_count == 1:
		accuracy_add -= 4.0
	if arm_count > 0:
		accuracy_add -= (1.0 - arm_best) * 12.0

	var melee_pct := 0.0
	var ranged_pct := 0.0
	var speed_pct := 0.0
	var carry_bonus := 0.0
	var torso_armor_bonus := 0.0
	var crit_chance_add := 0.0
	var bleed_total := 0.0

	for slot in SLOTS:
		if not has_part(slot):
			continue
		var p: Dictionary = parts[slot]
		bleed_total += float(p.get("bleed", 0.0))
		if is_destroyed(slot):
			continue
		var mods: Dictionary = GameDataScript.part_def(str(p["id"])).get("mods", {})
		accuracy_add += float(mods.get("accuracy", 0.0))
		evasion_add += float(mods.get("evasion", 0.0))
		speed_pct += float(mods.get("speed_pct", 0.0))
		melee_pct += float(mods.get("melee_damage_pct", 0.0))
		ranged_pct += float(mods.get("ranged_damage_pct", 0.0))
		carry_bonus += float(mods.get("carry_bonus", 0.0))
		crit_chance_add += float(mods.get("crit_chance", 0.0))
		if slot == "core":
			torso_armor_bonus += float(mods.get("torso_armor_bonus", 0.0))

	base_move *= (1.0 + speed_pct)
	if is_downed():
		base_move = 0.0
	return {
		"arm_count": arm_count,
		"arm_eff_best": arm_best,
		"arm_eff_avg": (arm_sum / float(arm_count)) if arm_count > 0 else 0.0,
		"leg_count": leg_count,
		"leg_eff_avg": (leg_sum / float(leg_count)) if leg_count > 0 else 0.0,
		"accuracy_add": accuracy_add,
		"sight_mult": sight_mult,
		"base_move_mult": base_move,
		"evasion_add": evasion_add,
		"melee_mod_pct": melee_pct,
		"ranged_mod_pct": ranged_pct,
		"carry_bonus": carry_bonus,
		"torso_armor_bonus": torso_armor_bonus,
		"crit_chance_add": crit_chance_add,
		"bleed_total": bleed_total,
		"can_attack": arm_count > 0 and not is_downed() and not is_dead(),
		"downed": is_downed(),
	}

func serialize() -> Dictionary:
	return {
		"parts": parts.duplicate(true),
		"emergency_cooldown": emergency_cooldown,
		"shock_rate_mult": shock_rate_mult,
	}

func deserialize(data: Dictionary) -> bool:
	var raw_parts: Dictionary = data.get("parts", {}) as Dictionary
	parts.clear()
	for slot in SLOTS:
		var entry: Dictionary = raw_parts.get(slot, {}) as Dictionary
		if entry.is_empty():
			parts[slot] = {}
			continue
		var id := str(entry.get("id", ""))
		var def := GameDataScript.part_def(id)
		if def.is_empty() or str(def.get("slot", "")) != slot:
			parts[slot] = {}
			continue
		var mhp := maxf(1.0, float(entry.get("max_hp", def.get("max_hp", 50.0))))
		parts[slot] = {
			"id": id,
			"hp": clampf(float(entry.get("hp", mhp)), 0.0, mhp),
			"max_hp": mhp,
			"bleed": clampf(float(entry.get("bleed", 0.0)), 0.0, 8.0),
			"armor_add": clampf(float(entry.get("armor_add", 0.0)), -20.0, 100.0),
		}
	emergency_cooldown = maxf(0.0, float(data.get("emergency_cooldown", 0.0)))
	shock_rate_mult = maxf(0.0, float(data.get("shock_rate_mult", 1.0)))
	_collapse_timer = 0.0
	_dead_emitted = is_dead()
	_last_downed = is_downed()
	return true

func _emit_state_change(slot: String) -> void:
	emit_signal("part_changed", slot)
	_emit_downed_transition()

func _emit_downed_transition() -> void:
	var now := is_downed()
	if now != _last_downed:
		_last_downed = now
		if now:
			_collapse_timer = 0.0
		emit_signal("downed_changed", now)

func _check_death_signal() -> void:
	if is_dead() and not _dead_emitted:
		_dead_emitted = true
		emit_signal("actor_died")
