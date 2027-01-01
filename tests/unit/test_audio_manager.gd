extends GutTest

const AUDIO_SCRIPT := "res://scripts/autoload/audio_manager.gd"

func test_audio_manager_safe_playback_and_volumes() -> void:
	if not ResourceLoader.exists(AUDIO_SCRIPT):
		assert_true(false, "RED: AudioManager missing")
		return
	var a = load(AUDIO_SCRIPT).new()
	add_child_autofree(a)
	assert_true(bool(a.call("has_method", "play_sfx")))
	a.call("apply_volumes", 0.5, 0.6)
	# Missing or unknown sound key and headless playback must never throw.
	a.call("play_sfx", "nonexistent_sound_key", Vector2.ZERO)
	a.call("play_sfx", "ui_click", Vector2.ZERO)
	a.call("set_music_track", "wastes")
	assert_almost_eq(float(a.get("music_volume")), 0.5, 0.001)
	assert_almost_eq(float(a.get("sfx_volume")), 0.6, 0.001)
