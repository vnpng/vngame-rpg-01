#!/usr/bin/env python3
"""Generate deterministic game balance JSON files for Rustbody: Wasteland."""
from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "data"
SLOTS = ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg", "core"]
SLOT_CN = {
    "head": "头部",
    "torso": "躯干",
    "left_arm": "左臂",
    "right_arm": "右臂",
    "left_leg": "左腿",
    "right_leg": "右腿",
    "core": "芯核",
}
SERIES = {
    "flesh": {
        "cn": "血肉", "tier": 1, "material": "flesh", "color": [0.76, 0.57, 0.46],
        "stats": {
            "head": (52, 2, 2), "torso": (95, 4, 8),
            "left_arm": (58, 2, 4), "right_arm": (58, 2, 4),
            "left_leg": (64, 2, 5), "right_leg": (64, 2, 5), "core": (60, 3, 2),
        },
        "mods": {},
        "desc": "原生组织，医疗凝胶可修，易出血且怕酸液。",
    },
    "scrap": {
        "cn": "铆接", "tier": 2, "material": "metal", "color": [0.49, 0.53, 0.57],
        "stats": {
            "head": (72, 6, 4), "torso": (130, 10, 16),
            "left_arm": (78, 6, 7), "right_arm": (78, 6, 7),
            "left_leg": (86, 6, 9), "right_leg": (86, 6, 9), "core": (88, 7, 5),
        },
        "mods": {
            "head": {"accuracy": 2}, "torso": {},
            "left_arm": {"melee_damage_pct": 0.05}, "right_arm": {"melee_damage_pct": 0.05},
            "left_leg": {"carry_bonus": 3}, "right_leg": {"carry_bonus": 3}, "core": {"torso_armor_bonus": 1},
        },
        "desc": "废料铆接金属义体，耐打、几乎不出血、不怕酸液。",
    },
    "industrial": {
        "cn": "工业重甲", "tier": 3, "material": "metal", "color": [0.33, 0.41, 0.50],
        "stats": {
            "head": (105, 13, 7), "torso": (185, 19, 26),
            "left_arm": (115, 13, 11), "right_arm": (115, 13, 11),
            "left_leg": (125, 12, 14), "right_leg": (125, 12, 14), "core": (120, 12, 8),
        },
        "mods": {
            "head": {"accuracy": 4}, "torso": {"carry_bonus": 8, "accuracy": -2},
            "left_arm": {"melee_damage_pct": 0.15, "ranged_damage_pct": 0.05},
            "right_arm": {"melee_damage_pct": 0.15, "ranged_damage_pct": 0.05},
            "left_leg": {"carry_bonus": 10}, "right_leg": {"carry_bonus": 10},
            "core": {"torso_armor_bonus": 3},
        },
        "desc": "重型工业外骨骼件，护甲与结构强度出色，但较重。",
    },
    "agile": {
        "cn": "猎手轻型", "tier": 3, "material": "metal", "color": [0.22, 0.53, 0.51],
        "stats": {
            "head": (82, 8, 3), "torso": (140, 13, 12),
            "left_arm": (88, 8, 5), "right_arm": (88, 8, 5),
            "left_leg": (95, 8, 7), "right_leg": (95, 8, 7), "core": (100, 8, 4),
        },
        "mods": {
            "head": {"accuracy": 6}, "torso": {"evasion": 4, "speed_pct": 0.05},
            "left_arm": {"accuracy": 5, "ranged_damage_pct": 0.06},
            "right_arm": {"accuracy": 5, "ranged_damage_pct": 0.06},
            "left_leg": {"speed_pct": 0.12, "evasion": 5}, "right_leg": {"speed_pct": 0.12, "evasion": 5},
            "core": {"crit_chance": 3, "evasion": 2},
        },
        "desc": "轻量伺服外骨骼，提升命中、机动与闪避。",
    },
    "proto": {
        "cn": "原型实验", "tier": 4, "material": "synthetic", "color": [0.86, 0.86, 0.80],
        "stats": {
            "head": (138, 18, 4), "torso": (235, 26, 15),
            "left_arm": (135, 17, 6), "right_arm": (135, 17, 6),
            "left_leg": (145, 18, 8), "right_leg": (145, 18, 8), "core": (150, 16, 5),
        },
        "mods": {
            "head": {"accuracy": 9, "crit_chance": 3},
            "torso": {"evasion": 5, "melee_damage_pct": 0.08, "ranged_damage_pct": 0.08},
            "left_arm": {"melee_damage_pct": 0.20, "ranged_damage_pct": 0.14},
            "right_arm": {"melee_damage_pct": 0.20, "ranged_damage_pct": 0.14},
            "left_leg": {"speed_pct": 0.16, "evasion": 7, "carry_bonus": 6},
            "right_leg": {"speed_pct": 0.16, "evasion": 7, "carry_bonus": 6},
            "core": {"torso_armor_bonus": 4, "crit_chance": 3, "ranged_damage_pct": 0.05},
        },
        "desc": "装配医院实验级合成义体，性能顶尖，维修包维护效率更高。",
    },
}


def body_mix(series: list[str]) -> dict[str, str]:
    assert len(series) == 7
    return {slot: f"part_{series[i]}_{slot}" for i, slot in enumerate(SLOTS)}


def make_parts() -> dict:
    out = {}
    for series, info in SERIES.items():
        for slot in SLOTS:
            hp, armor, weight = info["stats"][slot]
            tier = info["tier"]
            value = round(8 + tier * tier * 3 + hp * 0.22 + armor * 1.4 + (6 if series == "proto" else 0))
            pid = f"part_{series}_{slot}"
            out[pid] = {
                "id": pid,
                "name": info["cn"] + SLOT_CN[slot],
                "slot": slot,
                "tier": tier,
                "series": series,
                "max_hp": float(hp),
                "armor": float(armor),
                "material": info["material"],
                "weight": float(weight),
                "value": int(value),
                "mods": info["mods"].get(slot, {}),
                "color": info["color"],
                "desc": info["desc"],
            }
    assert len(out) == 35
    return out


WEAPONS_LIST = [
    # id, name, category, kind, damage, pellets, cooldown, range, pen, hands, acc, bleed, ammo_id, ap_shot, mag, reload, infinite, weight, value, tier, desc
    ("wrench", "管钳", "melee", "kinetic", 24, 1, 0.95, 62, 4, 1, 86, 0.06, "", 0, 0, 0.0, False, 6.0, 30, 1, "可靠的废铁管钳，打击稳定。"),
    ("machete", "废料砍刀", "melee", "slash", 21, 1, 0.68, 64, 3, 1, 85, 0.30, "", 0, 0, 0.0, False, 3.5, 38, 1, "轻快锋利，容易造成出血与断肢。"),
    ("surgical_saw", "医用电骨锯", "melee", "slash", 26, 1, 0.62, 62, 6, 1, 86, 0.38, "", 0, 0, 0.0, False, 4.0, 72, 2, "叛变医官的切割机，专为拆解身体设计。"),
    ("heavy_hammer", "液压锤", "melee", "kinetic", 42, 1, 1.45, 74, 11, 2, 76, 0.04, "", 0, 0, 0.0, False, 10.0, 95, 2, "双手重击，轻松砸碎护甲与肢体。"),
    ("proto_blade", "相位骨刀", "melee", "slash", 38, 1, 0.64, 72, 15, 1, 88, 0.25, "", 0, 0, 0.0, False, 3.0, 180, 4, "实验高频刃，切割义体如同切布。"),
    ("pistol", "铆钉手枪", "ranged", "kinetic", 22, 1, 0.58, 340, 5, 1, 80, 0.12, "ammo", 1, 10, 1.2, False, 3.0, 65, 1, "单手铆钉枪，稳定易维护。"),
    ("smg", "铆钉冲锋枪", "ranged", "kinetic", 14, 1, 0.24, 290, 3, 2, 74, 0.10, "ammo", 1, 24, 1.55, False, 5.0, 120, 2, "极高射速压制肢体，耗弹较快。"),
    ("shotgun", "碎钉霰弹枪", "ranged", "kinetic", 12, 3, 1.15, 250, 5, 2, 82, 0.14, "ammo", 2, 6, 1.6, False, 7.0, 130, 2, "一次喷射三枚碎钉，近距离毁肢利器。"),
    ("rifle", "线圈步枪", "ranged", "kinetic", 34, 1, 0.88, 480, 14, 2, 80, 0.10, "ammo", 2, 10, 1.45, False, 6.5, 155, 3, "高穿透电磁步枪，射程远。"),
    ("arc_gun", "电弧器", "ranged", "shock", 26, 1, 0.95, 370, 9, 2, 81, 0.03, "ammo", 3, 8, 1.5, False, 6.0, 165, 3, "释放电弧，对金属义体伤害极高并可能短路。"),
    ("proto_rifle", "零式线圈枪", "ranged", "kinetic", 42, 1, 0.72, 530, 20, 2, 84, 0.10, "ammo", 2, 12, 1.3, False, 5.5, 260, 4, "装配医院的高配实验线圈枪。"),
    ("boss_cannon", "监工重铆炮", "ranged", "kinetic", 23, 2, 0.95, 450, 16, 2, 77, 0.12, "", 0, 999, 0.0, True, 12.0, 300, 4, "监工内置供弹重炮，双臂受损会无法使用。"),
    ("fists", "枪托/徒手", "melee", "kinetic", 10, 1, 0.85, 52, 1, 1, 84, 0.04, "", 0, 0, 0.0, False, 0.0, 0, 1, "无武器、无手臂外选择或无弹药时的近战兜底。"),
]


def make_weapons() -> dict:
    keys = ["id", "name", "category", "kind", "damage", "pellets", "cooldown", "range", "penetration", "hands", "accuracy", "bleed_chance", "ammo_id", "ammo_per_shot", "mag_size", "reload_time", "infinite_ammo", "weight", "value", "tier", "desc"]
    out = {}
    for row in WEAPONS_LIST:
        d = dict(zip(keys, row))
        d["weight"] = float(d["weight"])
        out[d["id"]] = d
    return out


ITEMS = {
    "med_gel": {"id": "med_gel", "name": "医疗凝胶", "kind": "consumable", "weight": 0.4, "value": 18, "stackable": True, "desc": "治疗血肉部件、止血，或对损毁的血肉躯干紧急封创。"},
    "repair_kit": {"id": "repair_kit", "name": "维修包", "kind": "consumable", "weight": 0.8, "value": 24, "stackable": True, "desc": "维修金属/合成部件，也能封补金属躯干或修理终端。"},
    "ammo": {"id": "ammo", "name": "通用弹药", "kind": "consumable", "weight": 0.04, "value": 1, "stackable": True, "desc": "标准废土弹药，手枪、步枪、霰弹与电弧器通用。"},
    "ration": {"id": "ration", "name": "强化口粮", "kind": "consumable", "weight": 0.35, "value": 10, "stackable": True, "desc": "食用后修复一个部件并振奋精神，短时间内移速与命中提升。"},
    "energy_cell": {"id": "energy_cell", "name": "能源组件", "kind": "quest", "weight": 2.0, "value": 0, "stackable": False, "desc": "缝补站信号终端急需的高密度电池。"},
    "hospital_key": {"id": "hospital_key", "name": "医院通行密钥", "kind": "quest", "weight": 0.2, "value": 0, "stackable": False, "desc": "开启装配医院南侧门禁，不会被消耗。"},
    "surgical_case": {"id": "surgical_case", "name": "医生的手术箱", "kind": "quest", "weight": 3.0, "value": 0, "stackable": False, "desc": "白芷医生遗落在废弃诊所的专业手术箱。"},
    "central_core": {"id": "central_core", "name": "中枢芯核", "kind": "quest", "weight": 4.0, "value": 0, "stackable": False, "desc": "装配医院的核心控制芯核，带回缝补站终端上传。"},
}


def make_archetypes() -> dict:
    return {
        "hero": {
            "id": "hero", "name": "阿铁", "team": "squad", "faction_label": "缝补者", "role": "combat", "ai_style": "player",
            "level": 1, "attrs": {"strength": 6, "agility": 6, "perception": 6, "engineering": 6},
            "body": body_mix(["flesh", "flesh", "flesh", "scrap", "flesh", "flesh", "flesh"]),
            "weapon": "wrench", "inventory": {"pistol": 1, "ammo": 40, "med_gel": 3, "repair_kit": 2, "ration": 2, "part_scrap_left_arm": 1},
            "xp": 0, "sight": 520.0, "target_bias": {}, "has_capacitor": True, "can_flee": False,
            "scale": 1.0, "accent_color": [0.31, 0.82, 0.77], "loot_tier": 2,
        },
        "companion_alan": {
            "id": "companion_alan", "name": "阿岚", "team": "civilian", "faction_label": "自由枪手", "role": "recruitable", "ai_style": "recruitable",
            "level": 2, "attrs": {"strength": 4, "agility": 7, "perception": 8, "engineering": 4},
            "body": body_mix(["agile", "flesh", "scrap", "scrap", "agile", "agile", "flesh"]),
            "weapon": "pistol", "inventory": {"ammo": 70, "med_gel": 2, "repair_kit": 1},
            "xp": 28, "sight": 540.0, "target_bias": {"left_leg": 1.3, "right_leg": 1.3}, "has_capacitor": True, "can_flee": True,
            "recruit_cost": 0, "scale": 0.98, "accent_color": [0.36, 0.76, 0.92], "loot_tier": 2,
        },
        "companion_anvil": {
            "id": "companion_anvil", "name": "铁砧", "team": "civilian", "faction_label": "重装工匠", "role": "recruitable", "ai_style": "recruitable",
            "level": 3, "attrs": {"strength": 9, "agility": 4, "perception": 4, "engineering": 6},
            "body": body_mix(["scrap", "scrap", "industrial", "scrap", "scrap", "scrap", "scrap"]),
            "weapon": "heavy_hammer", "inventory": {"repair_kit": 2, "ration": 1},
            "xp": 32, "sight": 480.0, "target_bias": {"torso": 1.5}, "has_capacitor": True, "can_flee": False,
            "recruit_cost": 40, "scale": 1.12, "accent_color": [0.92, 0.62, 0.28], "loot_tier": 3,
        },
        "companion_lingqi": {
            "id": "companion_lingqi", "name": "零柒", "team": "civilian", "faction_label": "迷途斥候", "role": "recruitable", "ai_style": "recruitable",
            "level": 3, "attrs": {"strength": 4, "agility": 8, "perception": 7, "engineering": 5},
            "body": body_mix(["scrap", "flesh", "flesh", "scrap", "flesh", "agile", "flesh"]),
            "weapon": "pistol", "inventory": {"ammo": 35, "med_gel": 1},
            "xp": 32, "sight": 560.0, "target_bias": {"head": 1.3}, "has_capacitor": True, "can_flee": True,
            "recruit_cost": 0, "scale": 0.95, "accent_color": [0.75, 0.65, 0.95], "loot_tier": 2,
        },
        "merchant": {
            "id": "merchant", "name": "老铁", "team": "civilian", "faction_label": "缝补站商人", "role": "merchant", "ai_style": "merchant",
            "level": 4, "attrs": {"strength": 6, "agility": 4, "perception": 6, "engineering": 8},
            "body": body_mix(["scrap", "scrap", "scrap", "scrap", "scrap", "scrap", "scrap"]),
            "weapon": "fists", "inventory": {}, "xp": 0, "sight": 450.0, "target_bias": {}, "has_capacitor": True, "can_flee": False,
            "scale": 1.04, "accent_color": [0.95, 0.78, 0.30], "loot_tier": 2,
        },
        "doctor": {
            "id": "doctor", "name": "白芷", "team": "civilian", "faction_label": "缝补站医生", "role": "doctor", "ai_style": "doctor",
            "level": 4, "attrs": {"strength": 4, "agility": 5, "perception": 8, "engineering": 8},
            "body": body_mix(["agile", "flesh", "scrap", "flesh", "flesh", "flesh", "scrap"]),
            "weapon": "surgical_saw", "inventory": {}, "xp": 0, "sight": 450.0, "target_bias": {}, "has_capacitor": True, "can_flee": False,
            "scale": 0.98, "accent_color": [0.45, 0.92, 0.70], "loot_tier": 2,
        },
        "scavenger": {
            "id": "scavenger", "name": "拾荒暴徒", "team": "bandit", "faction_label": "拾荒匪帮", "role": "combat", "ai_style": "melee",
            "level": 1, "attrs": {"strength": 5, "agility": 4, "perception": 4, "engineering": 1},
            "body": body_mix(["flesh", "flesh", "flesh", "scrap", "flesh", "flesh", "flesh"]),
            "weapon": "wrench", "inventory": {}, "xp": 26, "sight": 465.0, "target_bias": {"torso": 1.4}, "has_capacitor": False, "can_flee": True,
            "scale": 1.0, "accent_color": [0.88, 0.35, 0.28], "loot_tier": 1,
        },
        "knifer": {
            "id": "knifer", "name": "快刀游匪", "team": "bandit", "faction_label": "赤锈帮", "role": "combat", "ai_style": "rusher",
            "level": 2, "attrs": {"strength": 6, "agility": 7, "perception": 4, "engineering": 1},
            "body": body_mix(["flesh", "flesh", "scrap", "scrap", "scrap", "scrap", "flesh"]),
            "weapon": "machete", "inventory": {}, "xp": 32, "sight": 500.0, "target_bias": {"left_leg": 1.4, "right_leg": 1.4}, "has_capacitor": False, "can_flee": True,
            "scale": 0.96, "accent_color": [0.92, 0.30, 0.22], "loot_tier": 1,
        },
        "gunner": {
            "id": "gunner", "name": "铆钉枪手", "team": "bandit", "faction_label": "赤锈帮", "role": "combat", "ai_style": "gunner",
            "level": 2, "attrs": {"strength": 4, "agility": 5, "perception": 7, "engineering": 2},
            "body": body_mix(["flesh", "scrap", "scrap", "scrap", "flesh", "flesh", "flesh"]),
            "weapon": "pistol", "inventory": {"ammo": 80}, "xp": 38, "sight": 485.0, "target_bias": {"right_arm": 1.3, "torso": 1.3}, "has_capacitor": False, "can_flee": True,
            "scale": 1.0, "accent_color": [0.90, 0.42, 0.25], "loot_tier": 1,
        },
        "hunter": {
            "id": "hunter", "name": "荒原猎手", "team": "bandit", "faction_label": "荒原猎团", "role": "combat", "ai_style": "sniper",
            "level": 3, "attrs": {"strength": 4, "agility": 6, "perception": 9, "engineering": 2},
            "body": body_mix(["agile", "flesh", "scrap", "scrap", "agile", "agile", "scrap"]),
            "weapon": "rifle", "inventory": {"ammo": 60, "med_gel": 1}, "xp": 48, "sight": 580.0, "target_bias": {"left_leg": 1.6, "right_leg": 1.6, "head": 1.3}, "has_capacitor": False, "can_flee": True,
            "scale": 0.98, "accent_color": [0.78, 0.36, 0.52], "loot_tier": 2,
        },
        "brute": {
            "id": "brute", "name": "重甲镇压者", "team": "bandit", "faction_label": "赤锈帮", "role": "combat", "ai_style": "tank",
            "level": 4, "attrs": {"strength": 8, "agility": 3, "perception": 5, "engineering": 2},
            "body": body_mix(["industrial", "industrial", "industrial", "industrial", "scrap", "scrap", "scrap"]),
            "weapon": "shotgun", "inventory": {"ammo": 40, "repair_kit": 1}, "xp": 65, "sight": 500.0, "target_bias": {"torso": 1.5}, "has_capacitor": False, "can_flee": False,
            "scale": 1.18, "accent_color": [0.84, 0.24, 0.22], "loot_tier": 3,
        },
        "surgeon": {
            "id": "surgeon", "name": "叛变医官", "team": "hospital", "faction_label": "装配医院", "role": "combat", "ai_style": "support",
            "level": 4, "attrs": {"strength": 4, "agility": 6, "perception": 8, "engineering": 8},
            "body": body_mix(["agile", "scrap", "scrap", "scrap", "agile", "agile", "scrap"]),
            "weapon": "arc_gun", "inventory": {"ammo": 50, "repair_kit": 2}, "xp": 58, "sight": 540.0, "target_bias": {"left_arm": 1.7, "right_arm": 1.7}, "has_capacitor": False, "can_flee": True,
            "scale": 1.0, "accent_color": [0.75, 0.35, 0.88], "loot_tier": 3,
        },
        "enforcer": {
            "id": "enforcer", "name": "医院重装卫兵", "team": "hospital", "faction_label": "装配医院", "role": "combat", "ai_style": "tank",
            "level": 4, "attrs": {"strength": 7, "agility": 4, "perception": 7, "engineering": 4},
            "body": body_mix(["industrial", "industrial", "industrial", "industrial", "industrial", "industrial", "scrap"]),
            "weapon": "arc_gun", "inventory": {"ammo": 60, "repair_kit": 1}, "xp": 72, "sight": 540.0, "target_bias": {"torso": 1.3}, "has_capacitor": False, "can_flee": False,
            "scale": 1.15, "accent_color": [0.45, 0.58, 0.95], "loot_tier": 3,
        },
        "captain": {
            "id": "captain", "name": "赤锈队长", "team": "bandit", "faction_label": "赤锈营地统领", "role": "boss", "ai_style": "captain",
            "level": 5, "attrs": {"strength": 7, "agility": 5, "perception": 8, "engineering": 4},
            "body": body_mix(["industrial", "industrial", "industrial", "industrial", "scrap", "scrap", "scrap"]),
            "weapon": "rifle", "inventory": {"ammo": 90, "med_gel": 2, "repair_kit": 2}, "xp": 180, "sight": 560.0, "target_bias": {"torso": 1.4}, "has_capacitor": False, "can_flee": False,
            "scale": 1.22, "accent_color": [1.0, 0.25, 0.20], "loot_tier": 4,
        },
        "boss": {
            "id": "boss", "name": "装配监工·赫菲", "team": "hospital", "faction_label": "装配医院主宰", "role": "boss", "ai_style": "boss",
            "level": 8, "attrs": {"strength": 9, "agility": 6, "perception": 10, "engineering": 9},
            "body": body_mix(["industrial", "proto", "industrial", "industrial", "industrial", "industrial", "proto"]),
            "weapon": "boss_cannon", "inventory": {}, "xp": 600, "sight": 640.0, "target_bias": {"torso": 1.2, "right_arm": 1.1}, "has_capacitor": False, "can_flee": False,
            "scale": 1.45, "accent_color": [0.92, 0.25, 0.72], "loot_tier": 4,
        },
    }


def main() -> None:
    DATA.mkdir(parents=True, exist_ok=True)
    files = {
        "parts.json": make_parts(),
        "weapons.json": make_weapons(),
        "items.json": ITEMS,
        "archetypes.json": make_archetypes(),
        "loot.json": {
            "shop_stock_refresh_seconds": 360.0,
            "shop_weapons": ["wrench", "machete", "pistol", "smg", "shotgun", "rifle", "arc_gun"],
            "loot_by_tier": {
                "1": {"scrap": [10, 24], "ammo": [8, 22], "gel_chance": 0.45, "kit_chance": 0.28, "ration_chance": 0.3, "parts_count": [1, 2]},
                "2": {"scrap": [18, 38], "ammo": [14, 30], "gel_chance": 0.48, "kit_chance": 0.35, "ration_chance": 0.3, "parts_count": [1, 2]},
                "3": {"scrap": [28, 55], "ammo": [18, 38], "gel_chance": 0.55, "kit_chance": 0.45, "ration_chance": 0.35, "parts_count": [2, 3]},
                "4": {"scrap": [60, 120], "ammo": [28, 55], "gel_chance": 0.8, "kit_chance": 0.7, "ration_chance": 0.5, "parts_count": [3, 3]},
            },
            "salvage_rewards": {"scrap": [8, 18], "ammo_chance": 0.30, "kit_chance": 0.20},
        },
        "balance.json": {
            "level_cap": 12, "attribute_cap": 20, "base_attrs": 5,
            "shock_core_loss_per_sec": 2.2, "boss_shock_mult": 0.25,
            "capacitor_delay": 10.0, "capacitor_cooldown": 90.0, "capacitor_torso_restore_pct": 0.15, "capacitor_core_cost": 8.0,
            "pulse_cooldown": 10.0, "pulse_radius": 135.0, "pulse_base_damage": 8.0,
            "interact_range": 105.0, "assembly_range": 165.0, "carry_range": 75.0,
            "safe_zone_center": [1050, 3400], "safe_zone_radius": 620,
            "autosave_interval_real_sec": 90, "salvage_respawn_sec": 120.0,
            "landmarks": {
                "base_terminal": [1050, 3400], "base_assembly": [1160, 3360],
                "base_stash": [940, 3340], "base_bed": [960, 3500],
                "beacon_base": [1050, 3540], "merchant": [1230, 3480],
                "doctor": [880, 3470], "recruit_alan": [1210, 3320],
                "recruit_anvil": [900, 3290], "hero_spawn": [1080, 3440],
                "wastes_beacon": [2550, 3050], "power_box": [2750, 2720],
                "wastes_assembly": [2350, 2450], "clinic_crate": [3350, 3650],
                "lingqi_pos": [2150, 3050], "lingqi_crate": [2110, 3100],
                "camp_beacon": [4660, 2440], "captain_pos": [4650, 2050],
                "hospital_beacon": [5400, 1380], "hospital_gate": [5200, 1330],
                "hospital_assembly": [5000, 960], "boss_pos": [5200, 820]
            },
            "difficulty": {
                "easy": {"name": "拾荒者（轻松）", "enemy_damage": 0.82, "sight_mult": 0.9, "start_scrap": 75},
                "normal": {"name": "流浪者（标准）", "enemy_damage": 1.0, "sight_mult": 1.0, "start_scrap": 55},
                "hard": {"name": "锈铁（残酷）", "enemy_damage": 1.2, "sight_mult": 1.08, "start_scrap": 40},
            },
        },
    }
    for name, obj in files.items():
        (DATA / name).write_text(json.dumps(obj, ensure_ascii=False, indent=2), encoding="utf-8")
        print("wrote", name, len(obj))


if __name__ == "__main__":
    main()
