class_name GameData
extends RefCounted

const UID_SCRIPT = preload("res://scripts/core/uid_gen.gd")

static var loaded: bool = false
static var parts: Dictionary = {}
static var weapons: Dictionary = {}
static var items: Dictionary = {}
static var archetypes: Dictionary = {}
static var loot: Dictionary = {}
static var balance: Dictionary = {}

const SLOTS: Array[String] = ["head", "torso", "left_arm", "right_arm", "left_leg", "right_leg", "core"]
const SLOT_NAMES: Dictionary = {
	"head": "头部",
	"torso": "躯干",
	"left_arm": "左臂",
	"right_arm": "右臂",
	"left_leg": "左腿",
	"right_leg": "右腿",
	"core": "芯核",
}

static func ensure_loaded(force: bool = false) -> void:
	if loaded and not force:
		return
	parts = _read_json_dict("res://data/parts.json")
	weapons = _read_json_dict("res://data/weapons.json")
	items = _read_json_dict("res://data/items.json")
	archetypes = _read_json_dict("res://data/archetypes.json")
	loot = _read_json_dict("res://data/loot.json")
	balance = _read_json_dict("res://data/balance.json")
	loaded = true

static func _read_json_dict(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("缺少数据文件: " + path)
		return {}
	var text := FileAccess.get_file_as_string(path)
	var parser := JSON.new()
	var err := parser.parse(text)
	if err != OK or not (parser.data is Dictionary):
		push_error("JSON 数据解析失败: " + path + " 行 " + str(parser.get_error_line()) + " " + parser.get_error_message())
		return {}
	return parser.data as Dictionary

static func part_def(id: String) -> Dictionary:
	ensure_loaded()
	return parts.get(id, {})

static func weapon_def(id: String) -> Dictionary:
	ensure_loaded()
	if id == "" or not weapons.has(id):
		return weapons.get("fists", {})
	return weapons[id]

static func item_def(id: String) -> Dictionary:
	ensure_loaded()
	return items.get(id, {})

static func archetype(id: String) -> Dictionary:
	ensure_loaded()
	return archetypes.get(id, {})

static func item_kind(id: String) -> String:
	ensure_loaded()
	if parts.has(id):
		return "part"
	if weapons.has(id) and id != "fists":
		return "weapon"
	if items.has(id):
		return str(items[id].get("kind", "consumable"))
	return ""

static func item_name(id: String) -> String:
	ensure_loaded()
	if parts.has(id):
		return str(parts[id]["name"])
	if weapons.has(id):
		return str(weapons[id]["name"])
	if items.has(id):
		return str(items[id]["name"])
	return id

static func item_weight(id: String) -> float:
	ensure_loaded()
	if parts.has(id):
		return float(parts[id]["weight"])
	if weapons.has(id):
		return float(weapons[id]["weight"])
	if items.has(id):
		return float(items[id]["weight"])
	return 0.0

static func item_value(id: String) -> int:
	ensure_loaded()
	if parts.has(id):
		return int(parts[id]["value"])
	if weapons.has(id):
		return int(weapons[id]["value"])
	if items.has(id):
		return int(items[id]["value"])
	return 0

static func is_stackable(id: String) -> bool:
	ensure_loaded()
	if items.has(id):
		return bool(items[id].get("stackable", false))
	return false

static func make_item_entry(id: String, count: int = 1, hp: float = -1.0) -> Dictionary:
	ensure_loaded()
	var kind := item_kind(id)
	if kind == "" or count <= 0:
		return {}
	if kind == "part":
		var pd := part_def(id)
		var mhp := float(pd.get("max_hp", 50.0))
		var actual_hp := mhp if hp < 0.0 else clampf(hp, 0.0, mhp)
		return {
			"uid": UID_SCRIPT.next_uid(),
			"id": id,
			"count": 1,
			"hp": actual_hp,
			"max_hp": mhp,
		}
	if kind == "weapon":
		return {
			"uid": UID_SCRIPT.next_uid(),
			"id": id,
			"count": 1,
			"hp": 0.0,
			"max_hp": 0.0,
		}
	return {
		"uid": UID_SCRIPT.next_uid(),
		"id": id,
		"count": count,
		"hp": 0.0,
		"max_hp": 0.0,
	}
