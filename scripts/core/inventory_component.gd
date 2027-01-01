class_name InventoryComponent
extends Node

signal inventory_changed

const GameDataScript = preload("res://scripts/core/game_data.gd")
const UIDScript = preload("res://scripts/core/uid_gen.gd")

var entries: Array[Dictionary] = []

func add_item(id: String, count: int = 1, hp: float = -1.0) -> Array:
	var affected: Array = []
	if count <= 0:
		return affected
	var kind := GameDataScript.item_kind(id)
	if kind == "":
		push_warning("忽略未知物品 id: " + id)
		return affected
	if GameDataScript.is_stackable(id):
		var remaining := count
		for i in range(entries.size()):
			if remaining <= 0:
				break
			var e: Dictionary = entries[i]
			if str(e["id"]) == id and int(e["count"]) < 999:
				var take := mini(remaining, 999 - int(e["count"]))
				e["count"] = int(e["count"]) + take
				entries[i] = e
				remaining -= take
				affected.append(e["uid"])
		while remaining > 0:
			var stack_n := mini(remaining, 999)
			var ne := GameDataScript.make_item_entry(id, stack_n)
			entries.append(ne)
			affected.append(ne["uid"])
			remaining -= stack_n
	else:
		for _n in range(count):
			var ne := GameDataScript.make_item_entry(id, 1, hp)
			if not ne.is_empty():
				entries.append(ne)
				affected.append(ne["uid"])
	emit_signal("inventory_changed")
	return affected

func insert_entry(entry: Dictionary) -> bool:
	var id := str(entry.get("id", ""))
	if GameDataScript.item_kind(id) == "":
		return false
	var copy := entry.duplicate(true)
	if str(copy.get("uid", "")) == "":
		copy["uid"] = UIDScript.next_uid()
	copy["count"] = maxi(1, int(copy.get("count", 1)))
	if GameDataScript.item_kind(id) == "part":
		copy["count"] = 1
		var def := GameDataScript.part_def(id)
		var mhp := maxf(1.0, float(copy.get("max_hp", def.get("max_hp", 50.0))))
		copy["max_hp"] = mhp
		copy["hp"] = clampf(float(copy.get("hp", mhp)), 0.0, mhp)
	else:
		copy["hp"] = 0.0
		copy["max_hp"] = 0.0
	entries.append(copy)
	emit_signal("inventory_changed")
	return true

func find_entry(uid: String) -> Dictionary:
	for e in entries:
		if str(e["uid"]) == uid:
			return e
	return {}

func has_uid(uid: String) -> bool:
	return not find_entry(uid).is_empty()

func take_entry(uid: String) -> Dictionary:
	for i in range(entries.size()):
		if str(entries[i]["uid"]) == uid:
			var e: Dictionary = entries[i]
			entries.remove_at(i)
			emit_signal("inventory_changed")
			return e
	return {}

func remove_entry(uid: String, count: int = -1) -> Dictionary:
	for i in range(entries.size()):
		var e: Dictionary = entries[i]
		if str(e["uid"]) != uid:
			continue
		if GameDataScript.is_stackable(str(e["id"])) and count > 0 and count < int(e["count"]):
			var part_e := e.duplicate(true)
			part_e["count"] = count
			part_e["uid"] = UIDScript.next_uid()
			e["count"] = int(e["count"]) - count
			entries[i] = e
			emit_signal("inventory_changed")
			return part_e
		entries.remove_at(i)
		emit_signal("inventory_changed")
		return e
	return {}

func remove_item(id: String, count: int) -> bool:
	if count <= 0:
		return true
	if count_id(id) < count:
		return false
	var remaining := count
	for i in range(entries.size() - 1, -1, -1):
		if remaining <= 0:
			break
		var e: Dictionary = entries[i]
		if str(e["id"]) != id:
			continue
		var take := mini(remaining, int(e["count"]))
		e["count"] = int(e["count"]) - take
		remaining -= take
		if int(e["count"]) <= 0:
			entries.remove_at(i)
		else:
			entries[i] = e
	emit_signal("inventory_changed")
	return true

func consume_id(id: String, count: int) -> bool:
	return remove_item(id, count)

func count_id(id: String) -> int:
	var total := 0
	for e in entries:
		if str(e["id"]) == id:
			total += int(e["count"])
	return total

func get_entries(filter_kind: String = "", slot: String = "") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in entries:
		var kind := GameDataScript.item_kind(str(e["id"]))
		if filter_kind != "" and kind != filter_kind:
			continue
		if slot != "" and str(GameDataScript.part_def(str(e["id"])).get("slot", "")) != slot:
			continue
		out.append(e)
	return out

func part_entries_for_slot(slot: String) -> Array:
	return get_entries("part", slot)

func total_weight() -> float:
	var w := 0.0
	for e in entries:
		w += GameDataScript.item_weight(str(e["id"])) * float(e["count"])
	return w

func serialize() -> Array:
	return entries.duplicate(true)

func deserialize(data: Array) -> bool:
	entries.clear()
	for raw in data:
		if not (raw is Dictionary):
			continue
		var d: Dictionary = raw
		var id := str(d.get("id", ""))
		if GameDataScript.item_kind(id) == "":
			continue
		var uid := str(d.get("uid", UIDScript.next_uid()))
		if uid == "":
			uid = UIDScript.next_uid()
		var count := maxi(1, mini(999, int(d.get("count", 1))))
		if GameDataScript.item_kind(id) == "part":
			var def := GameDataScript.part_def(id)
			var mhp := maxf(1.0, float(d.get("max_hp", def.get("max_hp", 50.0))))
			entries.append({"uid": uid, "id": id, "count": 1, "hp": clampf(float(d.get("hp", mhp)), 0.0, mhp), "max_hp": mhp})
		elif GameDataScript.item_kind(id) == "weapon":
			entries.append({"uid": uid, "id": id, "count": 1, "hp": 0.0, "max_hp": 0.0})
		else:
			entries.append({"uid": uid, "id": id, "count": count, "hp": 0.0, "max_hp": 0.0})
	emit_signal("inventory_changed")
	return true
