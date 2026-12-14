extends RefCounted

const Trip = preload("res://expedition.gd")
const Items = preload("res://item_catalog.gd")
var path: String
var _data := ConfigFile.new()


func _init(file := "user://bunker-v1.cfg") -> void:
	path = file


func write(trip: Trip, cans: int) -> bool:
	# Checkpoints are only taken safely at home. Keep a copy independent
	# of further edits to the current run.
	if not trip.finished or trip.place != Trip.Place.BUNKER:
		return false
	_data.set_value("home", "day", trip.day)
	_data.set_value("home", "signalled", trip.signalled)
	_data.set_value("home", "notes", trip.notes.duplicate())
	_data.set_value("home", "bag", trip.bag.contents.duplicate())
	_data.set_value("home", "lit", trip.bag.lantern_lit)
	_data.set_value("home", "cans", cans)
	return _data.save(path) == OK


func available() -> bool:
	if not FileAccess.file_exists(path) or _data.load(path) != OK:
		return false
	var inventory: Variant = _data.get_value("home", "bag", {})
	var notes: Variant = _data.get_value("home", "notes", {})
	if not inventory is Dictionary or not notes is Dictionary:
		return false
	for key in inventory:
		if not Items.ITEMS.has(key) or not inventory[key] is int or inventory[key] < 1:
			return false
	for key in notes:
		if not notes[key] is String:
			return false
	return (_data.get_value("home", "day", 0) in [1, 2]
		and _data.get_value("home", "cans", 0) in [2, 3]
		and notes.has_all([&"book", &"stock", &"home"])
		and inventory.has_all([&"water", &"lantern", &"thermos"]))


func morning() -> bool:
	return _data.get_value("home", "day", 1) == 2


func restore(trip: Trip) -> int:
	trip.finished = true
	trip.entered = true
	trip.travelled = true
	trip.day = _data.get_value("home", "day")
	trip.notes = _data.get_value("home", "notes").duplicate()
	trip.signalled = _data.get_value("home", "signalled", false)
	trip.bag.contents = _data.get_value("home", "bag").duplicate()
	trip.bag.select(&"lantern")
	if trip.bag.lantern_lit != _data.get_value("home", "lit", false):
		trip.bag._toggle_lantern()
	trip.bag.changed.emit()
	return _data.get_value("home", "cans")
