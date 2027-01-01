class_name SaveSystem
extends RefCounted

const SAVE_VERSION: int = 1
const SETTINGS_VERSION: int = 1

static func save_to_path(path: String, data: Dictionary) -> Error:
	var payload := data.duplicate(true)
	if not payload.has("version"):
		payload["version"] = SAVE_VERSION
	var text := JSON.stringify(payload, "  ")
	var tmp_path := path + ".tmp"
	var bak_path := path + ".bak"
	_make_parent(path)
	var tmp_g := _global(tmp_path)
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(tmp_g)
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text)
	var write_err := f.get_error()
	f.close()
	if write_err != OK or not FileAccess.file_exists(tmp_path):
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(tmp_g)
		return write_err if write_err != OK else ERR_FILE_CANT_WRITE

	var path_g := _global(path)
	var bak_g := _global(bak_path)
	if FileAccess.file_exists(path):
		if FileAccess.file_exists(bak_path):
			DirAccess.remove_absolute(bak_g)
		var ren_bak := DirAccess.rename_absolute(path_g, bak_g)
		if ren_bak != OK:
			DirAccess.remove_absolute(tmp_g)
			return ren_bak
	var ren_main := DirAccess.rename_absolute(tmp_g, path_g)
	if ren_main != OK:
		if FileAccess.file_exists(bak_path):
			DirAccess.rename_absolute(bak_g, path_g)
		return ren_main
	return OK

static func load_from_path(path: String) -> Dictionary:
	var candidates := [path, path + ".bak"]
	var last_error := "没有找到可用存档"
	for i in range(candidates.size()):
		var p := str(candidates[i])
		if not FileAccess.file_exists(p):
			continue
		var text := FileAccess.get_file_as_string(p)
		var parser := JSON.new()
		var err := parser.parse(text)
		if err != OK or not (parser.data is Dictionary):
			last_error = "存档文件已损坏或 JSON 不完整"
			continue
		var checked := validate_data(parser.data as Dictionary)
		if bool(checked["ok"]):
			return {
				"ok": true,
				"data": checked["data"],
				"source_path": p,
				"used_backup": i == 1,
				"error": "",
			}
		last_error = str(checked["reason"])
	return {"ok": false, "data": {}, "source_path": path, "used_backup": false, "error": last_error}

static func validate_data(raw: Dictionary) -> Dictionary:
	if not raw.has("version"):
		return {"ok": false, "data": {}, "reason": "存档缺少版本号"}
	var vt := typeof(raw["version"])
	if vt != TYPE_INT and vt != TYPE_FLOAT:
		return {"ok": false, "data": {}, "reason": "存档版本号类型无效"}
	var v := int(raw["version"])
	if v > SAVE_VERSION:
		return {"ok": false, "data": {}, "reason": "存档来自更高版本（v%d），当前支持 v%d" % [v, SAVE_VERSION]}
	if v < 1:
		return {"ok": false, "data": {}, "reason": "存档版本号无效"}

	var d := raw.duplicate(true)
	while v < SAVE_VERSION:
		v += 1
		d["version"] = v
	if not (d.get("quest") is Dictionary):
		return {"ok": false, "data": {}, "reason": "存档缺少任务数据"}
	if not (d.get("actors") is Array):
		return {"ok": false, "data": {}, "reason": "存档缺少角色列表"}
	if typeof(d.get("wallet_scrap")) not in [TYPE_INT, TYPE_FLOAT]:
		return {"ok": false, "data": {}, "reason": "存档废料字段无效"}
	if not (d.get("active_party_ids") is Array):
		return {"ok": false, "data": {}, "reason": "存档缺少外出小队列表"}
	d["wallet_scrap"] = maxi(0, int(d["wallet_scrap"]))
	d["version"] = SAVE_VERSION
	return {"ok": true, "data": d, "reason": ""}

static func save_settings(path: String, settings: Dictionary) -> Error:
	var clean := default_settings()
	for k in clean.keys():
		if settings.has(k):
			clean[k] = settings[k]
	clean["version"] = SETTINGS_VERSION
	clean["music_volume"] = clampf(float(clean["music_volume"]), 0.0, 1.0)
	clean["sfx_volume"] = clampf(float(clean["sfx_volume"]), 0.0, 1.0)
	for k in ["screen_shake", "damage_numbers", "auto_pause_hit", "colorblind"]:
		if typeof(clean[k]) != TYPE_BOOL:
			clean[k] = default_settings()[k]
	return _write_plain_json(path, clean)

static func load_settings(path: String) -> Dictionary:
	var defaults := default_settings()
	if not FileAccess.file_exists(path):
		return defaults
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK or not (parser.data is Dictionary):
		return defaults
	var d: Dictionary = parser.data
	for k in defaults.keys():
		if d.has(k):
			defaults[k] = d[k]
	defaults["music_volume"] = clampf(float(defaults["music_volume"]), 0.0, 1.0)
	defaults["sfx_volume"] = clampf(float(defaults["sfx_volume"]), 0.0, 1.0)
	for k in ["screen_shake", "damage_numbers", "auto_pause_hit", "colorblind"]:
		if typeof(defaults[k]) != TYPE_BOOL:
			defaults[k] = true
	return defaults

static func default_settings() -> Dictionary:
	return {
		"version": 1,
		"music_volume": 0.65,
		"sfx_volume": 0.80,
		"screen_shake": true,
		"damage_numbers": true,
		"auto_pause_hit": false,
		"colorblind": false,
	}

static func _write_plain_json(path: String, data: Dictionary) -> Error:
	_make_parent(path)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(data, "  "))
	var err := f.get_error()
	f.close()
	return err

static func _make_parent(path: String) -> void:
	var p := _global(path)
	DirAccess.make_dir_recursive_absolute(p.get_base_dir())

static func _global(path: String) -> String:
	if path.begins_with("user://") or path.begins_with("res://"):
		return ProjectSettings.globalize_path(path)
	return path
