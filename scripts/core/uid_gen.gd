class_name UIDGen
extends RefCounted

static var _counter: int = 1000

static func reset(seed_value: int = 1000) -> void:
	_counter = maxi(1000, seed_value)

static func next_uid(prefix: String = "it") -> String:
	_counter += 1
	return "%s_%06d" % [prefix, _counter]

static func next_int_id() -> int:
	_counter += 1
	return _counter
