extends Node

signal speed_changed(index: int)
signal wallet_changed(scrap: int)
signal toast_requested(text: String, color: Color)
signal victory_triggered
signal game_over_triggered
signal autosave_requested
signal settings_changed

const QuestScript = preload("res://scripts/core/quest_manager.gd")
const InventoryScript = preload("res://scripts/core/inventory_component.gd")
const SaveScript = preload("res://scripts/core/save_system.gd")
const GameDataScript = preload("res://scripts/core/game_data.gd")

const SPEED_STEPS: Array[float] = [0.0, 1.0, 2.0, 3.0]

var speed_index: int = 1
var last_nonzero_speed_index: int = 1
var modal_blocking: bool = false
var wallet_scrap: int = 55
var difficulty: String = "normal"
var game_seed: int = 20270101
var play_time: float = 0.0
var victory_achieved: bool = false
var settings: Dictionary = {
	"version": 1,
	"music_volume": 0.65,
	"sfx_volume": 0.8,
	"screen_shake": true,
	"damage_numbers": true,
	"auto_pause_hit": false,
	"colorblind": false,
}
var quest: Node
var stash: Node

func _init() -> void:
	quest = QuestScript.new()
	quest.name = "QuestManager"
	add_child(quest)
	quest.connect("toast_requested", Callable(self, "_on_quest_toast"))
	quest.connect("victory_triggered", Callable(self, "_on_quest_victory"))
	quest.connect("autosave_requested", Callable(self, "_on_autosave_requested"))
	stash = InventoryScript.new()
	stash.name = "SharedStash"
	add_child(stash)

func _ready() -> void:
	ensure_input_map()
	settings = SaveScript.load_settings("user://settings.json")
	apply_audio_settings()

func effective_speed() -> float:
	if modal_blocking:
		return 0.0
	return SPEED_STEPS[clampi(speed_index, 0, SPEED_STEPS.size() - 1)]

func set_speed_index(idx: int) -> void:
	speed_index = clampi(idx, 0, SPEED_STEPS.size() - 1)
	if speed_index > 0:
		last_nonzero_speed_index = speed_index
	emit_signal("speed_changed", speed_index)

func toggle_pause() -> void:
	if speed_index == 0:
		set_speed_index(maxi(1, last_nonzero_speed_index))
	else:
		last_nonzero_speed_index = speed_index
		set_speed_index(0)

func adjust_speed(delta: int) -> void:
	set_speed_index(speed_index + delta)

func set_modal_blocking(blocked: bool) -> void:
	modal_blocking = blocked

func add_scrap(amount: int) -> void:
	wallet_scrap = maxi(0, wallet_scrap + amount)
	emit_signal("wallet_changed", wallet_scrap)

func wallet_dict() -> Dictionary:
	return {"scrap": wallet_scrap}

func sync_wallet_from_dict(d: Dictionary) -> void:
	wallet_scrap = maxi(0, int(d.get("scrap", wallet_scrap)))
	emit_signal("wallet_changed", wallet_scrap)

func reset_for_new_game(diff: String = "normal", seed_value: int = 20270101) -> void:
	GameDataScript.ensure_loaded()
	difficulty = diff if GameDataScript.balance.get("difficulty", {}).has(diff) else "normal"
	game_seed = seed_value
	var diff_def: Dictionary = GameDataScript.balance["difficulty"][difficulty]
	wallet_scrap = int(diff_def.get("start_scrap", 55))
	victory_achieved = false
	play_time = 0.0
	modal_blocking = false
	set_speed_index(1)
	quest.reset()
	stash.entries.clear()
	stash.emit_signal("inventory_changed")
	emit_signal("wallet_changed", wallet_scrap)

func difficulty_enemy_damage_mult() -> float:
	GameDataScript.ensure_loaded()
	return float(GameDataScript.balance.get("difficulty", {}).get(difficulty, {}).get("enemy_damage", 1.0))

func difficulty_sight_mult() -> float:
	GameDataScript.ensure_loaded()
	return float(GameDataScript.balance.get("difficulty", {}).get(difficulty, {}).get("sight_mult", 1.0))

func update_settings(new_values: Dictionary) -> void:
	for k in settings.keys():
		if new_values.has(k):
			settings[k] = new_values[k]
	settings["music_volume"] = clampf(float(settings["music_volume"]), 0.0, 1.0)
	settings["sfx_volume"] = clampf(float(settings["sfx_volume"]), 0.0, 1.0)
	apply_audio_settings()
	var err := SaveScript.save_settings("user://settings.json", settings)
	if err != OK:
		push_warning("设置保存失败: " + str(err))
	emit_signal("settings_changed")

func apply_audio_settings() -> void:
	var audio := get_node_or_null("/root/AudioManager")
	if audio != null and audio.has_method("apply_volumes"):
		audio.call("apply_volumes", float(settings.get("music_volume", 0.65)), float(settings.get("sfx_volume", 0.8)))

func ensure_input_map() -> void:
	var bindings := {
		"move_up": [KEY_W, KEY_UP],
		"move_down": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"tactical_pause": [KEY_SPACE],
		"interact": [KEY_E],
		"quick_heal": [KEY_H],
		"carry": [KEY_F],
		"pulse": [KEY_Q],
		"reload": [KEY_R],
		"assembly": [KEY_B],
		"hold_toggle": [KEY_V],
		"stealth_toggle": [KEY_Z],
		"map_toggle": [KEY_M],
		"cycle_unit": [KEY_TAB],
		"speed_down": [KEY_MINUS, KEY_KP_SUBTRACT],
		"speed_up": [KEY_EQUAL, KEY_KP_ADD],
		"quick_save": [KEY_F5],
		"quick_load": [KEY_F9],
		"free_camera": [KEY_C],
		"pause_menu": [KEY_ESCAPE],
		"select_1": [KEY_1],
		"select_2": [KEY_2],
		"select_3": [KEY_3],
	}
	for action in bindings.keys():
		if not InputMap.has_action(action):
			InputMap.add_action(str(action), 0.2)
		for keycode in bindings[action]:
			var exists := false
			for ev in InputMap.action_get_events(str(action)):
				if ev is InputEventKey and int(ev.physical_keycode) == int(keycode):
					exists = true
					break
			if not exists:
				var ie := InputEventKey.new()
				ie.physical_keycode = int(keycode)
				InputMap.action_add_event(str(action), ie)

func _on_quest_toast(text: String, color: Color) -> void:
	emit_signal("toast_requested", text, color)

func _on_quest_victory() -> void:
	victory_achieved = true
	emit_signal("victory_triggered")

func _on_autosave_requested() -> void:
	emit_signal("autosave_requested")
