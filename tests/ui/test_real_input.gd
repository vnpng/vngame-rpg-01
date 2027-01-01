extends GutTest

func _frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame
		await get_tree().physics_frame

func _key(code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)

func _mouse_click(screen_pos: Vector2) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = screen_pos
	mv.global_position = screen_pos
	Input.parse_input_event(mv)
	await get_tree().process_frame
	var d := InputEventMouseButton.new()
	d.button_index = MOUSE_BUTTON_LEFT
	d.position = screen_pos
	d.global_position = screen_pos
	d.pressed = true
	Input.parse_input_event(d)
	await get_tree().process_frame
	var u := InputEventMouseButton.new()
	u.button_index = MOUSE_BUTTON_LEFT
	u.position = screen_pos
	u.global_position = screen_pos
	u.pressed = false
	Input.parse_input_event(u)
	await _frames(3)

func _make_main() -> Node:
	var m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child_autofree(m)
	m.call("start_new_game", "normal", 777, "测试")
	return m

func test_keyboard_wasd_moves_hero() -> void:
	var m = _make_main()
	await _frames(10)
	var world = m.get("world")
	var hero = world.call("find_actor_by_id", "hero")
	var p0: Vector2 = hero.get("position")
	_key(KEY_W, true)
	await _frames(30)
	_key(KEY_W, false)
	await _frames(5)
	_key(KEY_D, true)
	await _frames(30)
	_key(KEY_D, false)
	await _frames(5)
	var p1: Vector2 = hero.get("position")
	assert_gt(p0.y - p1.y, 20.0, "WASD W should move hero upward; moved dy=" + str(p0.y - p1.y))

func test_mouse_click_ground_moves_hero() -> void:
	var m = _make_main()
	await _frames(10)
	var world = m.get("world")
	var hero = world.call("find_actor_by_id", "hero")
	# Open safe patch inside Stitching Station free area (no enemies inside safe zone)
	hero.set("position", Vector2(1180, 3500))
	m.get("camera").set("position", Vector2(1180, 3500))
	await _frames(10)
	var p0: Vector2 = hero.get("position")
	var target_screen: Vector2 = get_tree().root.get_canvas_transform() * (p0 + Vector2(80, -40))
	await _mouse_click(target_screen)
	await _frames(60)
	var p1: Vector2 = hero.get("position")
	assert_gt(p0.distance_to(p1), 20.0, "mouse click ground should move hero; moved=" + str(p0.distance_to(p1)) + "px")

func test_shop_buy_button_real_click_after_scroll() -> void:
	var m = _make_main()
	await _frames(10)
	m.call("open_trade_modal")
	await _frames(8)
	var modal = m.get("modal")
	var buy_btn: Button = null
	for st in m.get("world").call("get_shop_stock"):
		if str(st["id"]) == "med_gel":
			buy_btn = modal.find_child("Buy_" + str(st["uid"]), true, false) as Button
			break
	assert_not_null(buy_btn, "med gel buy button exists")
	if buy_btn == null:
		return
	var n: Node = buy_btn
	while n != null:
		if n is ScrollContainer:
			(n as ScrollContainer).ensure_control_visible(buy_btn)
		n = n.get_parent()
	await _frames(10)
	var w0 := int(m.get("world").call("get_wallet"))
	await _mouse_click(buy_btn.get_global_rect().get_center())
	await _frames(5)
	var w1 := int(m.get("world").call("get_wallet"))
	assert_lt(w1, w0, "real mouse click on visible Buy button should spend scrap")
