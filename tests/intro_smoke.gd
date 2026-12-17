extends SceneTree

# The opening film: shown on a new game only, every frame has its picture and
# its narration in both languages, it fits in about a minute and a half, and
# the player can skip it at any moment.
const Main = preload("res://main.gd")
const Intro = preload("res://intro.gd")
const Voices = preload("res://voice_index.gd")
const VoicePlayer = preload("res://voice_player.gd")

var failures := 0
var app: Main


func _initialize() -> void:
	VoicePlayer.enabled = false
	_run.call_deferred()


func _run() -> void:
	app = preload("res://main.tscn").instantiate()
	app.saves = Main.Saves.new("user://intro-test-%d-" % Time.get_ticks_usec())
	root.add_child(app)

	# Content: pictures, effects and the bed exist, and the narration is recorded in both languages.
	var spoken := {"ru": 0.0, "en": 0.0}
	for frame: Array in Intro.FRAMES:
		var picture := load("res://art/%s.png" % frame[0]) as Texture2D
		_check(picture != null and picture.get_size() == Vector2(1280, 720), "Picture of " + frame[0])
		if not frame[2].is_empty():
			_check(load("res://sound/%s.wav" % frame[2][0]) is AudioStreamWAV, "Effect " + frame[2][0])
		var key: String = VoicePlayer.key_of(frame[1])
		_check(Voices.BY_PACK.get("intro", []).has(key), "Narration of %s is part of the intro pack" % frame[0])
		for language in ["ru", "en"]:
			var line := load("res://voice/%s/%s.mp3" % [language, key]) as AudioStreamMP3
			_check(line != null, "%s recording of %s" % [language, frame[0]])
			if line:
				spoken[language] += line.get_length()
		TranslationServer.set_locale("en")
		_check(tr(frame[1]) != frame[1], "English text of " + frame[0])
		TranslationServer.set_locale("ru")
	var drone := load("res://sound/intro_drone.wav") as AudioStreamWAV
	_check(drone != null and drone.loop_mode == AudioStreamWAV.LOOP_FORWARD, "The drone bed loops")
	for language: String in spoken:
		# Fade in, a breath after the voice and fade out around every picture.
		var length: float = spoken[language] + Intro.FRAMES.size() * (Intro.FADE_IN + 0.35 + Intro.FADE_OUT)
		print("Film length in %s: %.0f s" % [language, length])
		_check(length > 70.0 and length < 115.0, "The %s film lasts about a minute and a half (%.0f s)" % [language, length])
	var pack: Array = preload("res://level_stream.gd").PACKS["intro"]
	_check(pack[0] == "art/intro_hospital.png", "The first file of the pack is the first picture")

	# A new game starts with the film and plays every picture in turn.
	app._new_game()
	_check(app._intro != null and app.game == null, "A new game shows the film before the bunker")
	await process_frame
	await process_frame
	var film: Node = app._intro
	_check(film.running(), "The film is running")
	var seen := []
	for i in Intro.FRAMES.size():
		seen.append(film._index)
		film._clock = film._length
		await process_frame
	_check(seen == range(Intro.FRAMES.size()), "Every picture was shown in order: %s" % [seen])
	await process_frame
	_check(app.game != null and app._intro == null, "The bunker starts when the film ends")

	# Skipping works through the button, the keyboard and the pad.
	for how in ["button", "escape", "start"]:
		_back_to_menu()
		# The first run left an autosave, so a restart is confirmed first.
		app._new_game()
		_check(app._intro == null, "A restart waits for the confirmation (%s)" % how)
		app._begin()
		await process_frame
		await process_frame
		film = app._intro
		_check(film != null and app.game == null, "Film shown again (%s)" % how)
		film._clock = film._length
		await process_frame
		match how:
			"button":
				film._skip.pressed.emit()
			"escape":
				var key := InputEventKey.new()
				key.keycode = KEY_ESCAPE
				key.pressed = true
				film._input(key)
			"start":
				var pad := InputEventJoypadButton.new()
				pad.button_index = JOY_BUTTON_START
				pad.pressed = true
				film._input(pad)
		await process_frame
		await process_frame
		_check(app.game != null and app._intro == null, "Skipping with the %s starts the bunker" % how)

	# Continuing or loading a game never replays it, and a restart asks first.
	_back_to_menu()
	app._start(app.saves.read(Main.Saves.AUTO))
	await process_frame
	_check(app._intro == null and app.game != null, "Continuing a saved game skips the film")
	_back_to_menu()
	_check(not app.saves.latest().is_empty(), "A save exists now")
	app._new_game()
	_check(app._intro == null, "Starting over asks for confirmation before the film")
	app._begin()
	await process_frame
	_check(app._intro != null, "The confirmed new game shows the film")
	app._intro.skip()
	await process_frame
	await process_frame
	_check(app.game != null and app._intro == null, "The bunker starts after the confirmed new game")

	print("Intro smoke passed" if failures == 0 else "Intro smoke FAILED: %d" % failures)
	quit(failures)


func _back_to_menu() -> void:
	app._dispose()
	app._home()


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error("FAIL: " + message)
