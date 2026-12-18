extends SceneTree

const Main = preload("res://main.gd")
const Trip = preload("res://expedition.gd")
const Person = preload("res://person.gd")
const Scale = preload("res://world_scale.gd")
const WalkMap = preload("res://walk_map.gd")

var failures := 0
var app: Main


func _initialize() -> void:
	preload("res://voice_player.gd").enabled = false
	_run.call_deferred()


func _run() -> void:
	app = preload("res://main.tscn").instantiate()
	app.saves = Main.Saves.new("user://scale-test-%d-" % Time.get_ticks_usec())
	root.add_child(app)
	app._start({})
	var g := app.game
	_check(is_equal_approx(g.maxim.standing_height() / Scale.VERTICAL, 1.80), "Maxim's height")
	_check(is_equal_approx(g.iryna.standing_height() / Scale.VERTICAL, 1.71), "Iryna's height with hat")
	# Include the painted crown in the projected height and check every WebP
	# can be decoded without loading all the walking textures at once.
	for i in Person.WALK_SHEETS.size():
		var sheet := Person.WALK_SHEETS[i]
		for pose in sheet.frames.size():
			var image := sheet.decode(pose)
			_check(image != null and image.has_mipmaps() and image.get_height() >= 230, "HD walk frame %d/%d" % [i,pose])
			if image == null:
				continue
			var iryna := pose == Person.FIRST_IDLE + 1 or (pose >= Person.POSES_PER_PERSON and pose < Person.FIRST_IDLE)
			var actor := g.iryna if iryna else g.maxim
			actor.walk_direction = i as Person.Compass
			actor.walk_frame = -1 if pose >= Person.FIRST_IDLE else pose % Person.POSES_PER_PERSON
			var bounds := Rect2(sheet.origins[pose] * Person.SPRITE_SCALE - Person.FOOT_ORIGIN,
				Vector2(image.get_size()) * Person.SPRITE_SCALE)
			var rect := actor.head_rect()
			_check(bounds.has_point(rect.get_center()), "Head stays on body %d/%d" % [i,pose])
			if actor.walk_frame == -1:
				var crown := -minf(rect.position.y, bounds.position.y)
				_check(absf(crown - actor.standing_height()) < 0.10 * Scale.VERTICAL, "Standing height %d/%d" % [i,pose])
	# Cross-check the calibration edge against a different feature in each painting.
	_check(absf(242 / Scale.WIDTH - 1.83) < 0.05, "Bunker table width")
	_check(absf(180 * Scale.COURT / Scale.WIDTH - 1.85) < 0.15, "Bench width")
	_check(absf(102 * Scale.SHOP / Scale.VERTICAL - 0.92) < 0.08, "Pharmacy counter height")
	_check(absf(212 * Scale.TRACKS / Scale.VERTICAL - 2.10) < 0.15, "Tram door height")
	_check(absf(102 * Scale.DISTRICT / Scale.WIDTH - 0.96) < 0.10, "Apartment entrance width")
	_check(absf(104 * Scale.FLAT / Scale.VERTICAL - 0.76) < 0.07, "Dining table height")
	_check(absf(122 * Scale.CONVOY / Scale.WIDTH - 0.85) < 0.10, "Minibus doorway width")
	_check(absf(346 * Scale.MOTEL / Scale.VERTICAL - 2.00) < 0.08, "Room six door height")
	_check(absf(96 * Scale.MOTEL / Scale.WIDTH - 0.42) < 0.05, "Open register width")
	_check(absf(89 * Scale.MOTEL / Scale.DEPTH - 0.62) < 0.06, "Counter depth")
	_check(absf(103 * Scale.LANDING / Scale.WIDTH - 0.86) < 0.06, "Shelter entry width")
	_check(absf(441 * Scale.SHELTER / Scale.WIDTH - 2.04) < 0.08, "Cot length")
	_check(absf(213 * Scale.CELLAR / Scale.WIDTH - 1.03) < 0.07, "Cell doorway width")
	_check(absf(153 * Scale.GALLEY / Scale.VERTICAL - 0.79) < 0.04, "Kitchen worktop height")
	_check(absf(135 * Scale.JETTY / Scale.WIDTH - 0.91) < 0.07, "Gangway width")
	_check(absf(219 * Scale.BANK / Scale.WIDTH - 1.86) < 0.07, "Forest bench width")
	_check(absf(240 * Scale.GATE / Scale.VERTICAL - 2.2) < 0.08, "Watch hut door height")
	_check(absf(220 * Scale.HALL / Scale.VERTICAL - 2.05) < 0.08, "Hall doorway height")
	_check(absf(360 * Scale.SICKROOM / Scale.VERTICAL - 1.9) < 0.08, "Medicine cabinet height")
	_check(absf(235 * Scale.WARD / Scale.VERTICAL - 2.05) < 0.08, "Ward door height")
	_check(absf(227 * Scale.YARD / Scale.VERTICAL - 2.05) < 0.08, "Yard door height")
	_check(absf(55 * Scale.RAILS / Scale.VERTICAL - 0.6) < 0.04, "Handcar wheel height")
	_check(absf(84 * Scale.VILLAGE / Scale.VERTICAL - 0.9) < 0.04, "Well house frame height")
	_check(absf(193 * Scale.PLATFORM / Scale.VERTICAL - 2.0) < 0.08, "Station door height")
	_check(absf(172 * Scale.DUTY / Scale.VERTICAL - 0.88) < 0.04, "Stove body height")
	for area in range(1, Trip.PACK_KEYS.size()):
		g.trip.day = [1,1,1,2,3,3,4,4,5,5,6,6,6,7,7,7,8,8,8,9,10,11,11][area]
		g._enter_area(area, &"home", true)
		await _frames(3)
		var factor := g.trip.scale_factor()
		_check(g._trip_art.factor == factor and g.snapshot().world_scale == factor, "Shared scale in %s" % area)
		var visible := g._trip_art.extent * g._camera.zoom
		_check(visible.x >= 1280 and visible.y >= 720, "Frame covers viewport in %s" % area)
		var targets := g._targets()
		for key in targets:
			var goal: Vector2 = targets[key][0]
			var path := WalkMap.route(g._street, g._trip_art.extent, g.maxim.position, goal)
			_check(not path.is_empty() and path.back().distance_to(goal) <= g.TARGET_DISTANCE,
				"Reach %s in %s" % [key,area])
		# Only chapter one was shipped before world_scale was recorded.
		if area >= Trip.Place.LANDING:
			continue
		var old := g.snapshot()
		old.erase("world_scale")
		var ratio: float = Scale.LEGACY[area] / factor
		old.maxim *= ratio
		old.iryna *= ratio
		old.weather.prints = [[old.maxim, Vector2.RIGHT, 0.0]]
		var migrated := g._rescale_save(old)
		_check(migrated.maxim.is_equal_approx(g.maxim.position) and migrated.iryna.is_equal_approx(g.iryna.position),
			"Old positions in %s" % area)
		_check(migrated.weather.prints[0][0].is_equal_approx(g.maxim.position), "Footprint position in %s" % area)
		_check(g._rescale_save(migrated).maxim == migrated.maxim, "No second conversion in %s" % area)
	g.trip.day = 4
	g._enter_area(Trip.Place.MOTEL, &"sign", true)
	await _frames(3)
	g._finish_travel()
	await _frames(3)
	var keeper := g._street.get_node_or_null("Innkeeper") as Sprite2D
	_check(keeper != null and keeper.is_visible_in_tree(), "Clerk is in the room during her greeting")
	if keeper:
		var head := keeper.position - Vector2(0, Scale.SEATED_KEEPER - 20)
		var table := Trip.DayFour.COUNTER_TOP * Scale.MOTEL
		_check(table - head.y > 45 and table - head.y < 83, "Seated behind the desk")
		var at := g.get_canvas_transform() * head
		_check(at.y > 80 and at.y < 340 and g._dialogue.visible, "Keeper visible above dialogue")
		g._close_dialogue()
		await _frames(3)
		_check(not g._prompt_panel.get_global_rect().has_point(at), "Prompt avoids clerk")
		g._point(at)
		await _frames(4)
		_check(g._dialogue.visible and g._journey._portrait.visible, "Clicking the keeper starts the register scene")
	if "--previous" in OS.get_cmdline_user_args():
		await _previous()
	app._dispose()
	for slot in Main.Saves.COUNT:
		var file := app.saves.prefix + str(slot) + ".cfg"
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	await _frames(6)
	OS.delay_msec(150)
	if not failures:
		print("All locations, distances, legacy coordinates and innkeeper passed.")
	quit(failures)


func _previous() -> void:
	# Optional real v17 saves from the previous Web export.
	var previous := Main.Saves.new(OS.get_environment("ATS_TEST_DIR").path_join("v17-"))
	for index in [1,2,3]:
		var data := previous.read(index)
		_check(not data.is_empty(), "Provide v17-%s.cfg in ATS_TEST_DIR" % index)
		if data.is_empty():
			return
		app._start(data)
		await _frames(6)
		var g := app.game
		match index:
			1:
				_check(g._dialogue.visible and g._line_index == 2 and g._speaker.text == "Дежурная", "Resume greeting")
				_check(g.maxim.position.is_equal_approx(Vector2(401,733) * Scale.MOTEL), "Restore original spot")
			2:
				await _frames(350)
				_check(g._dialogue.visible and g._speaker.text == "Дежурная", "Resume walking to key rack")
			3:
				_check(g.maxim.position.distance_to(Trip.DayFour.KEEPER_FEET * Scale.MOTEL) > 60,
					"Old position behind counter moved clear of clerk")


func _frames(count: int) -> void:
	for i in count:
		await physics_frame


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error(detail)
