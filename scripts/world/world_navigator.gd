class_name WorldNavigator
extends RefCounted

var grid: AStarGrid2D = AStarGrid2D.new()
var cell_size: float = 80.0
var region: Rect2i = Rect2i()
var solid_rects: Array = []
var nav_version: int = 0
var map_size: Vector2 = Vector2(6400, 4600)

func setup_grid(p_map_size: Vector2, p_cell_size: float = 80.0) -> void:
	map_size = p_map_size
	cell_size = p_cell_size
	var cols := maxi(1, int(ceil(map_size.x / cell_size)))
	var rows := maxi(1, int(ceil(map_size.y / cell_size)))
	region = Rect2i(0, 0, cols, rows)
	grid.region = region
	grid.cell_size = Vector2(cell_size, cell_size)
	grid.offset = Vector2(cell_size * 0.5, cell_size * 0.5)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	grid.fill_solid_region(region, false)
	solid_rects.clear()
	nav_version += 1

func set_blocked_rects(rects: Array) -> void:
	if not grid.is_dirty() == false:
		grid.update()
	grid.fill_solid_region(region, false)
	solid_rects = rects.duplicate(true)
	for x in range(region.position.x, region.end.x):
		for y in range(region.position.y, region.end.y):
			var c := Vector2i(x, y)
			var r := cell_rect(c)
			for wall in solid_rects:
				var wr: Rect2 = wall
				if r.grow(6.0).intersects(wr):
					grid.set_point_solid(c, true)
					break
	nav_version += 1

func cell_rect(c: Vector2i) -> Rect2:
	return Rect2(Vector2(c.x, c.y) * cell_size, Vector2(cell_size, cell_size))

func cell_of(pos: Vector2) -> Vector2i:
	var x := clampi(int(floor(pos.x / cell_size)), region.position.x, region.end.x - 1)
	var y := clampi(int(floor(pos.y / cell_size)), region.position.y, region.end.y - 1)
	return Vector2i(x, y)

func local_of(c: Vector2i) -> Vector2:
	return Vector2((float(c.x) + 0.5) * cell_size, (float(c.y) + 0.5) * cell_size)

func is_cell_solid(c: Vector2i) -> bool:
	if not region.has_point(c):
		return true
	return grid.is_point_solid(c)

func is_rect_solid_for_path(pos: Vector2) -> bool:
	return is_cell_solid(cell_of(pos))

func nearest_walkable_cell(c: Vector2i) -> Vector2i:
	if not is_cell_solid(c):
		return c
	for radius in range(1, 14):
		for dx in range(-radius, radius + 1):
			for dy in range(-radius, radius + 1):
				if absi(dx) != radius and absi(dy) != radius:
					continue
				var cand := c + Vector2i(dx, dy)
				if not is_cell_solid(cand):
					return cand
	return Vector2i(clampi(c.x, 1, region.end.x - 2), clampi(c.y, 1, region.end.y - 2))

func nearest_walkable_point(pos: Vector2) -> Vector2:
	return local_of(nearest_walkable_cell(cell_of(pos)))

func find_path(from_pos: Vector2, to_pos: Vector2) -> PackedVector2Array:
	var start := nearest_walkable_cell(cell_of(from_pos))
	var goal := nearest_walkable_cell(cell_of(to_pos))
	var out := PackedVector2Array()
	if not is_cell_solid(start) and is_cell_solid(cell_of(to_pos)):
		pass
	var ids := grid.get_id_path(start, goal, true)
	for id in ids:
		out.append(local_of(id))
	if out.size() > 0 and from_pos.distance_to(out[0]) < cell_size * 0.6 and _segment_clear(from_pos, out[0]):
		out.remove_at(0)
	if _segment_clear(out[out.size() - 1] if out.size() > 0 else from_pos, to_pos):
		out.append(to_pos)
	elif out.is_empty():
		out.append(local_of(goal))
	return _simplify(out, from_pos)

func _simplify(path: PackedVector2Array, start_pos: Vector2) -> PackedVector2Array:
	# Only collapse collinear grid runs; never string-pull diagonals across obstacle corners.
	if path.size() < 3:
		return path
	var out := PackedVector2Array()
	out.append(path[0])
	var prev_dir := Vector2i((path[1] - start_pos).sign())
	var last_dir := Vector2i((path[1] - path[0]).sign())
	if path.size() > 1 and last_dir == Vector2i.ZERO:
		last_dir = prev_dir
	for i in range(1, path.size()):
		var prev := out[out.size() - 1]
		var dir := Vector2i.ZERO
		if i + 1 < path.size():
			var raw_dir := (path[i + 1] - path[i])
			dir = Vector2i(raw_dir.sign())
		if i < path.size() - 1 and dir != last_dir:
			out.append(path[i])
		last_dir = dir if dir != Vector2i.ZERO else last_dir
		if prev.distance_to(path[i]) < 1.0 and out.size() > 0:
			out[out.size() - 1] = path[i]
	if path[path.size() - 1] != out[out.size() - 1]:
		out.append(path[path.size() - 1])
	return out

func _segment_clear(a: Vector2, b: Vector2) -> bool:
	var dist := a.distance_to(b)
	var steps := maxi(1, int(ceil(dist / 16.0)))
	for i in range(steps + 1):
		var p := a.lerp(b, float(i) / float(steps))
		if is_rect_solid_for_path(p):
			return false
		for r in solid_rects:
			var rect: Rect2 = r
			if rect.grow(-2.0).has_point(p):
				return false
	return true
