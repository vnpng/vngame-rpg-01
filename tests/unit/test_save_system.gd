extends GutTest

const SAVE_SCRIPT := "res://scripts/core/save_system.gd"

func _paths(tag: String) -> Array:
	var base := "user://gut_save_tests/" + tag + "_" + str(Time.get_ticks_usec())
	return [base + ".json", base + ".json.bak", base + ".json.tmp"]

func _cleanup(paths: Array) -> void:
	for p in paths:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

func _sample() -> Dictionary:
	return {
		"version": 1,
		"wallet_scrap": 55,
		"quest": {"flags": {"terminal_on": true}},
		"actors": [{"persistent_id": "hero", "body": {"parts": {"left_arm": {"id": "part_flesh_left_arm", "hp": 12.5}}}}],
		"active_party_ids": ["hero"],
		"stash": [],
	}

func test_save_full_roundtrip() -> void:
	if not ResourceLoader.exists(SAVE_SCRIPT):
		assert_true(false, "RED: SaveSystem missing")
		return
	var s = load(SAVE_SCRIPT)
	var paths := _paths("round")
	_cleanup(paths)
	var data := _sample()
	var err: int = s.call("save_to_path", paths[0], data)
	assert_eq(err, OK)
	var loaded: Dictionary = s.call("load_from_path", paths[0])
	assert_true(bool(loaded["ok"]), str(loaded))
	assert_false(bool(loaded["used_backup"]))
	var d: Dictionary = loaded["data"]
	assert_eq(int(d["wallet_scrap"]), 55)
	assert_eq(String(d["actors"][0]["body"]["parts"]["left_arm"]["id"]), "part_flesh_left_arm")
	assert_almost_eq(float(d["actors"][0]["body"]["parts"]["left_arm"]["hp"]), 12.5, 0.001)
	_cleanup(paths)

func test_save_corrupt_falls_back_to_bak() -> void:
	var s = load(SAVE_SCRIPT)
	var paths := _paths("bak")
	_cleanup(paths)
	var d1 := _sample()
	d1["wallet_scrap"] = 10
	assert_eq(int(s.call("save_to_path", paths[0], d1)), OK)
	var d2 := _sample()
	d2["wallet_scrap"] = 99
	assert_eq(int(s.call("save_to_path", paths[0], d2)), OK, "second save rotates first into .bak")
	# Simulate crash/truncation on primary.
	var f := FileAccess.open(paths[0], FileAccess.WRITE)
	f.store_string("{\"version\": 1, \"wallet_")
	f.close()
	var loaded: Dictionary = s.call("load_from_path", paths[0])
	assert_true(bool(loaded["ok"]), "backup must recover")
	assert_true(bool(loaded["used_backup"]))
	assert_eq(int(loaded["data"]["wallet_scrap"]), 10)
	_cleanup(paths)

func test_save_newer_version_rejected() -> void:
	var s = load(SAVE_SCRIPT)
	var paths := _paths("future")
	_cleanup(paths)
	var future := _sample()
	future["version"] = 999
	assert_eq(int(s.call("save_to_path", paths[0], future)), OK)
	var loaded: Dictionary = s.call("load_from_path", paths[0])
	assert_false(bool(loaded["ok"]))
	# Schema missing key rejected too.
	var f := FileAccess.open(paths[0], FileAccess.WRITE)
	f.store_string("{\"version\": 1, \"wallet_scrap\": 5}")
	f.close()
	var bad: Dictionary = s.call("load_from_path", paths[0])
	assert_false(bool(bad["ok"]))
	_cleanup(paths)
