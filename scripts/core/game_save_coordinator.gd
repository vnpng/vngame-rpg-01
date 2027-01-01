class_name GameSaveCoordinator
extends RefCounted

const SaveScript = preload("res://scripts/core/save_system.gd")

var main: Node = null
var _last_autosave_ms: int = -100000

func slot_path(slot: int) -> String:
	return "user://saves/slot_%d.json" % clampi(slot, 1, 3)

func ref_path(ref: Variant) -> String:
	if str(ref) == "autosave":
		return "user://saves/autosave.json"
	return slot_path(int(ref))

func save_to_slot(slot: int, quiet: bool = false) -> bool:
	if main == null or str(main.get("mode")) != "playing":
		return false
	var world: Node2D = main.get("world")
	if world == null or _all_dead(world):
		main.call("show_toast", "小队全灭时不能覆盖存档，请读取之前的进度。", Color(1.0, 0.5, 0.4))
		return false
	return _write(world, slot_path(slot), quiet, "手动槽位 %d" % slot)

func autosave(force: bool = false) -> void:
	if main == null or str(main.get("mode")) != "playing":
		return
	var now := Time.get_ticks_msec()
	if not force and now - _last_autosave_ms < 15000:
		return
	if now - _last_autosave_ms < 2000:
		return
	var world: Node2D = main.get("world")
	if world == null or _all_dead(world):
		return
	_last_autosave_ms = now
	_write(world, "user://saves/autosave.json", true, "自动存档")

func _all_dead(world: Node2D) -> bool:
	var list: Array = world.call("active_party_units")
	if list.is_empty():
		return false
	for u in list:
		if not u.call("is_dead"):
			return false
	return true

func _write(world: Node2D, path: String, quiet: bool, label_text: String) -> bool:
	var snap: Dictionary = world.call("capture_save_data")
	snap["version"] = SaveScript.SAVE_VERSION
	var err := SaveScript.save_to_path(path, snap)
	if err != OK:
		main.call("show_toast", "保存失败（错误码 %d）：请检查磁盘空间或权限，旧存档未受影响。" % err, Color(1.0, 0.35, 0.35))
		return false
	if not quiet:
		main.call("show_toast", "已保存到" + label_text, Color(0.42, 0.92, 0.72))
	return true

func load_from_ref(ref: Variant) -> bool:
	return load_from_path(ref_path(ref))

func load_from_path(path: String) -> bool:
	if main == null:
		return false
	var loaded: Dictionary = SaveScript.load_from_path(path)
	if not bool(loaded.get("ok", false)):
		main.call("show_toast", "读档失败：" + str(loaded.get("error", "存档不可用")) + "（当前进度未改动）", Color(1.0, 0.38, 0.38))
		return false
	var ok: bool = main.call("apply_loaded_world", loaded["data"], bool(loaded.get("used_backup", false)))
	return ok

func continue_latest() -> bool:
	var candidates := ["user://saves/autosave.json", "user://saves/slot_1.json", "user://saves/slot_2.json", "user://saves/slot_3.json"]
	var valid_items: Array = []
	for p in candidates:
		var info: Dictionary = SaveScript.load_from_path(p)
		if bool(info.get("ok", false)):
			var gpath := ProjectSettings.globalize_path(p)
			valid_items.append({"path": p, "mtime": FileAccess.get_modified_time(gpath), "used_backup": info["used_backup"], "data": info["data"]})
	valid_items.sort_custom(func(a, b): return int(a["mtime"]) > int(b["mtime"]))
	for item in valid_items:
		if bool(main.call("apply_loaded_world", item["data"], bool(item["used_backup"]))):
			return true
	main.call("show_toast", "没有可读取的有效存档，请开始新的旅程。", Color(1.0, 0.72, 0.35))
	return false
