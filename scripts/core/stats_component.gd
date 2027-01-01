class_name StatsComponent
extends Node

signal stats_changed
signal level_up(new_level: int)

const GameDataScript = preload("res://scripts/core/game_data.gd")

const ATTR_NAMES: Dictionary = {
	"strength": "力量",
	"agility": "敏捷",
	"perception": "感知",
	"engineering": "工程",
}

var level: int = 1
var xp: int = 0
var attribute_points: int = 0
var attrs: Dictionary = {"strength": 5, "agility": 5, "perception": 5, "engineering": 5}
var well_fed_timer: float = 0.0

func setup_from_template(arch: Dictionary) -> void:
	level = clampi(int(arch.get("level", 1)), 1, int(GameDataScript.balance.get("level_cap", 12)))
	xp = 0
	attribute_points = int(arch.get("attribute_points", 0))
	attrs = {"strength": 5, "agility": 5, "perception": 5, "engineering": 5}
	var incoming: Dictionary = arch.get("attrs", {})
	for k in attrs.keys():
		attrs[k] = clampi(int(incoming.get(k, 5)), 1, int(GameDataScript.balance.get("attribute_cap", 20)))
	well_fed_timer = 0.0
	emit_signal("stats_changed")

static func xp_to_next(l: int) -> int:
	var k := maxi(0, l - 1)
	return 60 + 40 * k + 15 * k * k

func gain_xp(amount: int) -> int:
	if amount <= 0:
		return 0
	var cap := int(GameDataScript.balance.get("level_cap", 12))
	if level >= cap:
		xp = 0
		return 0
	xp += amount
	var gained := 0
	while level < cap and xp >= xp_to_next(level):
		xp -= xp_to_next(level)
		level += 1
		attribute_points += 2
		gained += 1
		emit_signal("level_up", level)
	if level >= cap:
		xp = 0
	emit_signal("stats_changed")
	return gained

func allocate_point(attr_name: String) -> bool:
	if not attrs.has(attr_name) or attribute_points <= 0:
		return false
	var cap := int(GameDataScript.balance.get("attribute_cap", 20))
	if int(attrs[attr_name]) >= cap:
		return false
	attrs[attr_name] = int(attrs[attr_name]) + 1
	attribute_points -= 1
	emit_signal("stats_changed")
	return true

func tick_status(delta: float) -> void:
	if well_fed_timer > 0.0:
		well_fed_timer = maxf(0.0, well_fed_timer - delta)

func carry_capacity(body: Variant) -> float:
	var torso: Dictionary = body.get_part("torso")
	var torso_ref := 95.0
	if not torso.is_empty():
		torso_ref = float(torso.get("max_hp", 95.0)) * (0.5 if body.is_downed() else 1.0)
	var bm: Dictionary = body.modifiers()
	return 45.0 + torso_ref * 0.12 + float(attrs.get("strength", 5)) * 4.0 + float(bm.get("carry_bonus", 0.0))

func derive(body: Variant, weapon: Dictionary, backpack_weight: float, has_ammo: bool = true, base_speed: float = 168.0) -> Dictionary:
	var w := weapon if not weapon.is_empty() else GameDataScript.weapon_def("fists")
	var bm: Dictionary = body.modifiers()
	var s := int(attrs.get("strength", 5))
	var a := int(attrs.get("agility", 5))
	var p := int(attrs.get("perception", 5))
	var e := int(attrs.get("engineering", 5))

	var cap := carry_capacity(body)
	var load_ratio := backpack_weight / maxf(10.0, cap)
	var enc_mult := 1.0
	if load_ratio > 1.0:
		enc_mult = clampf(1.0 - (load_ratio - 1.0) * 0.6, 0.45, 1.0)

	var move_mult := float(bm["base_move_mult"]) * (1.0 + maxf(0.0, float(a - 5)) * 0.012)
	if well_fed_timer > 0.0:
		move_mult *= 1.08

	var arm_best := float(bm.get("arm_eff_best", 1.0))
	var cd_mult := 1.0 / maxf(0.35, arm_best) if int(bm.get("arm_count", 0)) > 0 else 1.0
	cd_mult *= clampf(1.0 - maxf(0.0, float(a - 5)) * 0.012, 0.65, 1.0)
	cd_mult = clampf(cd_mult, 0.55, 2.8)

	return {
		"level": level,
		"strength": s,
		"agility": a,
		"perception": p,
		"engineering": e,
		"arm_count": int(bm["arm_count"]),
		"leg_count": int(bm["leg_count"]),
		"can_attack": bool(bm["can_attack"]),
		"downed": bool(bm["downed"]),
		"move_speed": base_speed * move_mult * enc_mult,
		"move_mult": move_mult * enc_mult,
		"accuracy_add": float(bm["accuracy_add"]) + maxf(0.0, float(p - 5)) * 2.0 + (6.0 if well_fed_timer > 0.0 else 0.0),
		"crit_chance": 5.0 + maxf(0.0, float(p - 5)) * 0.4 + float(bm["crit_chance_add"]),
		"evasion": clampf(6.0 + float(a - 5) * 1.4 + float(bm["evasion_add"]), 0.0, 45.0),
		"melee_damage_mult": maxf(0.4, 1.0 + maxf(0.0, float(s - 5)) * 0.07 + float(bm["melee_mod_pct"])),
		"ranged_damage_mult": maxf(0.4, 1.0 + maxf(0.0, float(p - 5)) * 0.03 + float(bm["ranged_mod_pct"])),
		"cooldown_mult": cd_mult,
		"range_bonus": maxf(0.0, float(p - 5)) * 8.0,
		"sight_mult": float(bm["sight_mult"]),
		"carry_capacity": cap,
		"backpack_weight": backpack_weight,
		"encumbrance_ratio": load_ratio,
		"has_ammo": has_ammo,
	}

func serialize() -> Dictionary:
	return {
		"level": level,
		"xp": xp,
		"attribute_points": attribute_points,
		"attrs": attrs.duplicate(true),
		"well_fed_timer": well_fed_timer,
	}

func deserialize(d: Dictionary) -> void:
	level = clampi(int(d.get("level", 1)), 1, 12)
	xp = maxi(0, int(d.get("xp", 0)))
	attribute_points = maxi(0, int(d.get("attribute_points", 0)))
	var incoming: Dictionary = d.get("attrs", {})
	for k in attrs.keys():
		attrs[k] = clampi(int(incoming.get(k, attrs[k])), 1, 20)
	well_fed_timer = maxf(0.0, float(d.get("well_fed_timer", 0.0)))
	emit_signal("stats_changed")
