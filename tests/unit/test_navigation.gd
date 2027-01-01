extends GutTest

const NAV_SCRIPT := "res://scripts/world/world_navigator.gd"

func test_navigation_and_cover_rules() -> void:
	if not ResourceLoader.exists(NAV_SCRIPT):
		assert_true(false, "RED: WorldNavigator missing")
		return
	var nav = load(NAV_SCRIPT).new()
	nav.call("setup_grid", Vector2(1600, 1200), 80.0)
	# Vertical wall x=400..480, y=0..800 leaving southern gap y=800..1200.
	var wall := Rect2(400, 0, 80, 800)
	nav.call("set_blocked_rects", [wall])
	assert_true(bool(nav.call("is_rect_solid_for_path", wall.get_center())))
	var from := Vector2(120, 300)
	var to := Vector2(900, 300)
	var path: PackedVector2Array = nav.call("find_path", from, to)
	assert_gt(path.size(), 1, "path found around wall")
	# Sample segments to verify none cross the solid rectangle interior (except endpoints margin).
	for i in range(path.size()):
		assert_false(bool(nav.call("is_rect_solid_for_path", path[i])), "waypoint not inside wall")
		var prev := from if i == 0 else path[i - 1]
		for step in range(1, 20):
			var p := prev.lerp(path[i], float(step) / 20.0)
			assert_false(wall.grow(-6.0).has_point(p), "path segment does not cut through solid wall")

func test_diagonal_corner_cutting_blocked() -> void:
	var nav = load(NAV_SCRIPT).new()
	nav.call("setup_grid", Vector2(800, 800), 80.0)
	# Block left and bottom of a 2x2 checkerboard leaving top-right and bottom-left diagonal only.
	# Cell (2,2) and (3,3) blocked: diagonal pass between (3,2) and (2,3) must not happen.
	var r1 := Rect2(2 * 80, 2 * 80, 80, 80)
	var r2 := Rect2(3 * 80, 3 * 80, 80, 80)
	nav.call("set_blocked_rects", [r1, r2])
	var path: PackedVector2Array = nav.call("find_path", Vector2(3 * 80 + 40, 2 * 80 + 40), Vector2(2 * 80 + 40, 3 * 80 + 40))
	assert_gt(path.size(), 1, "detour path found instead of crossing corner")
	for i in range(1, path.size()):
		var a := path[i - 1]
		var b := path[i]
		# No single-step diagonal crossing touching corners of r1/r2.
		if absf(a.x - b.x) > 30.0 and absf(a.y - b.y) > 30.0:
			var mid := a.lerp(b, 0.5)
			assert_false(r1.has_point(mid) or r2.has_point(mid), "diagonal segment avoids blocked corners")
