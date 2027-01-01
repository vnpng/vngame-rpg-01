class_name CombatResolver
extends RefCounted

const GameDataScript = preload("res://scripts/core/game_data.gd")

const BASE_WEIGHTS: Dictionary = {
	"head": 10.0,
	"torso": 32.0,
	"left_arm": 12.0,
	"right_arm": 12.0,
	"left_leg": 12.0,
	"right_leg": 12.0,
	"core": 0.0,
}

static func weighted_slot(target_body: Variant, preferred: String = "auto", target_bias: Dictionary = {}, rng: RandomNumberGenerator = null) -> String:
	if preferred != "" and preferred != "auto" and GameDataScript.SLOTS.has(preferred):
		if preferred == "core" and not target_body.is_downed():
			preferred = "auto"
		else:
			return preferred
	var r := rng if rng != null else _default_rng()
	var weights: Dictionary = {}
	var total := 0.0
	var downed := bool(target_body.is_downed())
	for slot in GameDataScript.SLOTS:
		if slot == "core":
			weights[slot] = 28.0 if downed else 0.0
		elif slot == "torso" and downed:
			weights[slot] = 14.0
		else:
			if target_body.is_empty(slot):
				weights[slot] = 0.0
			elif target_body.is_destroyed(slot):
				weights[slot] = float(BASE_WEIGHTS[slot]) * 0.35
			else:
				weights[slot] = float(BASE_WEIGHTS[slot])
		if weights[slot] > 0.0 and target_bias.has(slot):
			weights[slot] = float(weights[slot]) * maxf(0.0, float(target_bias[slot]))
		total += float(weights[slot])
	if total <= 0.0:
		return "core" if downed else "torso"
	var roll := r.randf() * total
	for slot in GameDataScript.SLOTS:
		roll -= float(weights.get(slot, 0.0))
		if roll <= 0.0:
			return str(slot)
	return "torso" if not downed else "core"

static func chance_to_hit(att_der: Dictionary, def_der: Dictionary, weapon: Dictionary, distance: float, preferred: String = "auto", target_downed: bool = false) -> float:
	var base_hit := float(weapon.get("accuracy", 80.0)) + float(att_der.get("accuracy_add", 0.0)) - float(def_der.get("evasion", 0.0))
	if target_downed:
		base_hit += 12.0
	var rng_max := maxf(1.0, float(weapon.get("range", 100.0)))
	var rr := distance / rng_max
	var distance_penalty := 0.0
	if rr > 0.65:
		distance_penalty = (rr - 0.65) / 0.35 * 22.0
	var preferred_penalty := 18.0 if (preferred != "" and preferred != "auto") else 0.0
	var two_hand_penalty := 18.0 if (int(weapon.get("hands", 1)) == 2 and int(att_der.get("arm_count", 2)) == 1) else 0.0
	return clampf(base_hit - distance_penalty - preferred_penalty - two_hand_penalty, 8.0, 96.0)

static func attack_cooldown(weapon: Dictionary, der: Dictionary) -> float:
	var cd := float(weapon.get("cooldown", 1.0)) * float(der.get("cooldown_mult", 1.0))
	if int(weapon.get("hands", 1)) == 2 and int(der.get("arm_count", 2)) == 1:
		cd *= 1.55
	return maxf(0.08, cd)

static func effective_max_range(weapon: Dictionary, der: Dictionary) -> float:
	return float(weapon.get("range", 100.0)) + float(der.get("range_bonus", 0.0))

static func resolve_bodies(
	_att_body: Variant,
	der_a: Dictionary,
	att_team: String,
	diff_mult: float,
	def_body: Variant,
	der_b: Dictionary,
	weapon: Dictionary,
	preferred: String,
	rng: RandomNumberGenerator,
	distance: float = -1.0
) -> Dictionary:
	var out := {
		"hit": false,
		"rejected": false,
		"reason": "",
		"slot": "",
		"damage": 0,
		"crit": false,
		"destroyed_now": false,
		"detached": false,
		"detached_part": {},
		"bleed_added": 0.0,
		"short_circuit": false,
		"hp_after": 0.0,
		"core_exposed": def_body.is_downed(),
		"downed": def_body.is_downed(),
		"killed": def_body.is_dead(),
		"message": "",
		"glancing": false,
	}
	if def_body.is_dead():
		out["reason"] = "目标已死亡"
		return out
	if not bool(der_a.get("can_attack", true)):
		out["reason"] = "当前身体无法使用武器（断臂或倒地）"
		return out
	if preferred == "core" and not def_body.is_downed():
		out["rejected"] = true
		out["reason"] = "芯核受躯干保护"
		return out

	var chosen := weighted_slot(def_body, preferred, {}, rng)
	var dist := maxf(0.0, distance) if distance >= 0.0 else 0.0
	var hc := chance_to_hit(der_a, der_b, weapon, dist, preferred, def_body.is_downed())
	if rng.randf() * 100.0 > hc:
		out["slot"] = chosen
		out["reason"] = "未命中"
		return out

	var actual := chosen
	if preferred != "" and preferred != "auto" and actual != "core":
		if def_body.is_empty(actual) or def_body.is_destroyed(actual):
			if rng.randf() < 0.35:
				out["slot"] = actual
				out["glancing"] = true
				out["reason"] = "擦过损毁部位"
				return out
			actual = "core" if def_body.is_downed() else "torso"
	if actual == "core" and not def_body.is_downed():
		actual = "torso"

	var kind := str(weapon.get("kind", "kinetic"))
	var category := str(weapon.get("category", "melee"))
	var raw := float(weapon.get("damage", 10.0))
	raw *= float(der_a.get("melee_damage_mult", 1.0)) if category == "melee" else float(der_a.get("ranged_damage_mult", 1.0))
	if int(weapon.get("hands", 1)) == 2 and int(der_a.get("arm_count", 2)) == 1:
		raw *= 0.72
	if att_team != "squad":
		raw *= diff_mult
	if kind == "shock":
		var mat := str(def_body.slot_info(actual).get("material", "flesh"))
		if mat == "metal":
			raw *= 1.5
		elif mat == "synthetic":
			raw *= 1.25
		else:
			raw *= 0.9

	var crit := false
	if rng.randf() * 100.0 < float(der_a.get("crit_chance", 5.0)):
		crit = true
		raw *= 1.6
	raw *= rng.randf_range(0.9, 1.1)

	var pen := float(weapon.get("penetration", 0.0))
	if actual != "core":
		var t_bonus := float(def_body.modifiers().get("torso_armor_bonus", 0.0))
		pen -= t_bonus
	var bleed_chance := float(weapon.get("bleed_chance", -1.0))
	var res: Dictionary = def_body.receive_hit(actual, raw, pen, kind, rng, bleed_chance)
	for k in ["damage", "destroyed_now", "detached", "detached_part", "bleed_added", "short_circuit", "hp_after", "core_exposed", "downed", "killed"]:
		out[k] = res.get(k, out[k])
	out["hit"] = true
	out["slot"] = actual
	out["crit"] = crit
	var slot_cn := str(GameDataScript.SLOT_NAMES.get(actual, actual))
	if bool(out["detached"]):
		out["message"] = "%s断落" % slot_cn
	elif bool(out["destroyed_now"]):
		out["message"] = "%s损毁" % slot_cn
	else:
		out["message"] = "%s-%d" % [slot_cn, int(out["damage"])]
	if crit:
		out["message"] = "暴击 " + str(out["message"])
	return out

static func _default_rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.randomize()
	return r
