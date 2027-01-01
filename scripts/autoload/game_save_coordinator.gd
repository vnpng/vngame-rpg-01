extends Node
## 存档协调器 · 统一管理存档、读档、自动存档与槽位逻辑。
## 所有存档操作都通过此单例进行，确保 World 状态、GameState、UI 三方同步。

signal save_completed(path: String)
signal load_completed(path: String)
signal save_failed(reason: String)
signal load_failed(reason: String)

const SaveSystem = preload("res://scripts/core/save_system.gd")

var _last_autosave_ms: int = -1000000
var _autosave_interval_ms: int = 90000  # 90 秒

func save_game(slot: int) -> bool:
	var path := _slot_path(slot)
	var world := _get_world()
	var gs := _get_game_state()
	if world == null or gs == null:
		emit_signal("save_failed", "世界或状态未初始化")
		return false
	var data: Dictionary = world.call("capture_save_data")
	data["slot"] = slot
	data["timestamp"] = Time.get_unix_time_from_system()
	var err := SaveSystem.save_to_path(path, data)
	if err == OK:
		emit_signal("save_completed", path)
		return true
	emit_signal("save_failed", "写入失败 (错误码 " + str(err) + ")")
	return false

func load_game(slot: int) -> bool:
	var path := _slot_path(slot)
	return _do_load(path)

func autosave(force: bool = false) -> bool:
	var now := Time.get_ticks_msec()
	if not force and now - _last_autosave_ms < _autosave_interval_ms:
		return false
	_last_autosave_ms = now
	return save_game(0)  # slot 0 = autosave

func quick_save() -> bool:
	return save_game(99)  # slot 99 = quick save

func quick_load() -> bool:
	return load_game(99)

func has_save(slot: int) -> bool:
	var path := _slot_path(slot)
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")

func get_save_info(slot: int) -> Dictionary:
	var path := _slot_path(slot)
	var result := SaveSystem.load_from_path(path)
	if result.get("ok", false):
		var d: Dictionary = result["data"]
		return {
			"exists": true,
			"slot": d.get("slot", slot),
			"timestamp": d.get("timestamp", 0),
			"scrap": d.get("scrap", 0),
			"play_time": d.get("play_time", 0.0),
			"active_party": d.get("active_party_ids", []),
			"main_progress": _main_progress_from_flags(d.get("flags", {})),
			"used_backup": result.get("used_backup", false),
		}
	return {"exists": false}

func _do_load(path: String) -> bool:
	var result := SaveSystem.load_from_path(path)
	if not result.get("ok", false):
		emit_signal("load_failed", str(result.get("reason", "未知错误")))
		return false
	var world := _get_world()
	var gs := _get_game_state()
	if world == null or gs == null:
		emit_signal("load_failed", "世界或状态未初始化")
		return false
	var data: Dictionary = result["data"]
	var ok := world.call("restore_save_data", data)
	if ok:
		emit_signal("load_completed", path)
		return true
	emit_signal("load_failed", "恢复数据失败")
	return false

func _slot_path(slot: int) -> String:
	if slot == 0:
		return "user://saves/autosave.json"
	elif slot == 99:
		return "user://saves/quicksave.json"
	return "user://saves/slot_%d.json" % slot

func _get_world() -> Node:
	var main := get_node_or_null("/root/Main")
	if main == null:
		return null
	return main.get("world")

func _get_game_state() -> Node:
	return get_node_or_null("/root/GameState")

func _main_progress_from_flags(flags: Dictionary) -> Dictionary:
	var keys := ["terminal_on", "power_installed", "captain_key", "boss_defeated", "central_core_installed"]
	var done := 0
	var first_undone := ""
	for k in keys:
		if flags.get(k, false):
			done += 1
		elif first_undone == "":
			first_undone = k
	return {"completed": done, "total": keys.size(), "next": first_undone}
