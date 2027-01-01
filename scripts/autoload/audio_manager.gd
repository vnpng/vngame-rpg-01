extends Node

const STREAM_PATHS: Dictionary = {
	"shoot_pistol": "res://assets/audio/shoot_pistol.ogg",
	"shoot_rifle": "res://assets/audio/shoot_rifle.ogg",
	"shoot_shotgun": "res://assets/audio/shoot_shotgun.ogg",
	"shoot_shock": "res://assets/audio/shoot_shock.ogg",
	"melee_swing": "res://assets/audio/melee_swing.ogg",
	"hit_flesh": "res://assets/audio/hit_flesh.ogg",
	"hit_metal": "res://assets/audio/hit_metal.ogg",
	"explosion": "res://assets/audio/explosion.ogg",
	"boss_slam": "res://assets/audio/boss_slam.ogg",
	"ui_click": "res://assets/audio/ui_click.ogg",
	"ui_confirm": "res://assets/audio/ui_confirm.ogg",
	"pickup": "res://assets/audio/pickup.ogg",
	"reload": "res://assets/audio/reload.ogg",
	"heal": "res://assets/audio/heal.ogg",
	"level_up": "res://assets/audio/level_up.ogg",
	"alarm": "res://assets/audio/alarm.ogg",
	"pulse": "res://assets/audio/pulse.ogg",
	"music_title": "res://assets/audio/music_title.ogg",
	"music_wastes": "res://assets/audio/music_wastes.ogg",
}

var music_volume: float = 0.65
var sfx_volume: float = 0.8

var _streams: Dictionary = {}
var _sfx_players: Array[AudioStreamPlayer] = []
var _music_players: Array[AudioStreamPlayer] = []
var _sfx_last_ms: Dictionary = {}
var _pool_cursor: int = 0
var _music_active: int = 0
var _current_music: String = ""
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_ensure_buses()
	for i in range(16):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_sfx_players.append(p)
	for i in range(2):
		var mp := AudioStreamPlayer.new()
		mp.bus = "Music"
		add_child(mp)
		_music_players.append(mp)
	_rng.seed = 778899
	_load_streams()
	apply_volumes(music_volume, sfx_volume)
	var gs := get_node_or_null("/root/GameState")
	if gs != null:
		apply_volumes(float(gs.settings.get("music_volume", 0.65)), float(gs.settings.get("sfx_volume", 0.8)))

func _ensure_buses() -> void:
	for bname in ["SFX", "Music"]:
		if AudioServer.get_bus_index(bname) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bname)
			AudioServer.set_bus_send(idx, "Master")

func _load_streams() -> void:
	_streams.clear()
	for key in STREAM_PATHS:
		var path := str(STREAM_PATHS[key])
		if ResourceLoader.exists(path):
			var s := ResourceLoader.load(path)
			if s is AudioStreamOggVorbis and str(key).begins_with("music_"):
				(s as AudioStreamOggVorbis).loop = true
			if s != null:
				_streams[key] = s

func apply_volumes(music: float, sfx: float) -> void:
	music_volume = clampf(music, 0.0, 1.0)
	sfx_volume = clampf(sfx, 0.0, 1.0)
	var mi := AudioServer.get_bus_index("Music")
	var si := AudioServer.get_bus_index("SFX")
	if mi >= 0:
		AudioServer.set_bus_volume_db(mi, linear_to_db(maxf(0.001, music_volume)))
		AudioServer.set_bus_mute(mi, music_volume <= 0.001)
	if si >= 0:
		AudioServer.set_bus_volume_db(si, linear_to_db(maxf(0.001, sfx_volume)))
		AudioServer.set_bus_mute(si, sfx_volume <= 0.001)
	for mp in _music_players:
		mp.volume_db = -3.0

func play_sfx(key: String, world_pos: Vector2 = Vector2.ZERO, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not _streams.has(key):
		return
	var now := Time.get_ticks_msec()
	var last := int(_sfx_last_ms.get(key, -10000))
	var throttle := 30
	if key in ["hit_flesh", "hit_metal"]:
		throttle = 40
	elif key == "ui_click":
		throttle = 20
	if now - last < throttle:
		return
	_sfx_last_ms[key] = now
	var chosen: AudioStreamPlayer = null
	for p in _sfx_players:
		if not p.playing:
			chosen = p
			break
	if chosen == null:
		chosen = _sfx_players[_pool_cursor % _sfx_players.size()]
		_pool_cursor += 1
	chosen.stop()
	chosen.stream = _streams[key]
	chosen.volume_db = volume_db
	chosen.pitch_scale = clampf(pitch * _rng.randf_range(0.95, 1.05), 0.5, 2.0)
	chosen.play()

func set_music_track(track_key: String) -> void:
	if track_key == "" or track_key == _current_music:
		return
	_current_music = track_key
	if DisplayServer.get_name() == "headless" or _music_players.is_empty():
		return
	var path := "res://assets/audio/music_" + track_key + ".ogg"
	var stream: AudioStream = _streams.get("music_" + track_key, null)
	if stream == null and ResourceLoader.exists(path):
		stream = ResourceLoader.load(path) as AudioStream
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		_streams["music_" + track_key] = stream
	if stream == null:
		return
	var old_p := _music_players[_music_active]
	_music_active = 1 - _music_active
	var new_p := _music_players[_music_active]
	new_p.stop()
	new_p.stream = stream
	new_p.volume_db = -32.0
	new_p.play()
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(new_p, "volume_db", -3.0, 1.4)
	if old_p.playing:
		tw.tween_property(old_p, "volume_db", -40.0, 1.2)
		tw.chain().tween_callback(Callable(old_p, "stop"))

func stop_music() -> void:
	_current_music = ""
	for mp in _music_players:
		if mp.playing:
			mp.stop()
