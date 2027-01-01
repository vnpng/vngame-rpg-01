extends GutTest

const GS_SCRIPT := "res://scripts/autoload/game_state.gd"

func test_speed_steps_pause_and_modal_freeze() -> void:
	if not ResourceLoader.exists(GS_SCRIPT):
		assert_true(false, "RED: GameState missing")
		return
	var gs = load(GS_SCRIPT).new()
	autofree(gs)
	assert_almost_eq(float(gs.call("effective_speed")), 1.0, 0.001)
	gs.call("set_speed_index", 3)
	assert_almost_eq(float(gs.call("effective_speed")), 3.0, 0.001)
	gs.call("toggle_pause")
	assert_almost_eq(float(gs.call("effective_speed")), 0.0, 0.001)
	gs.call("toggle_pause")
	assert_almost_eq(float(gs.call("effective_speed")), 3.0, 0.001, "unpause restores previous speed 3")
	gs.call("set_modal_blocking", true)
	assert_almost_eq(float(gs.call("effective_speed")), 0.0, 0.001, "modal blocks simulation")
	gs.call("set_modal_blocking", false)
	assert_almost_eq(float(gs.call("effective_speed")), 3.0, 0.001, "closing modal restores prior speed index")
	gs.call("adjust_speed", -1)
	gs.call("adjust_speed", -1)
	gs.call("adjust_speed", -1)
	assert_eq(int(gs.get("speed_index")), 0)
	gs.call("adjust_speed", 1)
	assert_eq(int(gs.get("speed_index")), 1)
