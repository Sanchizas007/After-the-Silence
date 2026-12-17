extends SceneTree

# Voice-over, ambience beds and footsteps: every file the game asks for exists,
# decodes, and is registered where the game looks for it.
const Voices = preload("res://voice_index.gd")
const VoicePlayer = preload("res://voice_player.gd")
const LevelStream = preload("res://level_stream.gd")
const Trip = preload("res://expedition.gd")
var game_script: GDScript = load("res://bunker.gd")
const SURFACES := ["snow", "wood", "concrete", "planks"]


func _initialize() -> void:
	var text := FileAccess.get_file_as_string("res://tools/voice/catalog.json")
	var catalog = JSON.parse_string(text)
	if not catalog is Array or catalog.is_empty():
		return _fail("tools/voice/catalog.json is missing or empty")
	var keys := {}
	for line: Dictionary in catalog:
		var key: String = line.key
		if VoicePlayer.key_of(line.source) != key:
			return _fail("Key does not match the source line: " + line.source)
		if keys.has(key):
			return _fail("Duplicate key " + key)
		keys[key] = true
		if not Voices.GAIN.has(key) or Voices.GAIN[key].size() != 2:
			return _fail("No loudness entry for " + key)
		if not Voices.BY_PACK.get(line.pack, []).has(key):
			return _fail("%s is not listed in the %s pack" % [key, line.pack])
		for language in ["ru", "en"]:
			var path := "res://voice/%s/%s.mp3" % [language, key]
			var stream := load(path) as AudioStreamMP3
			if stream == null:
				return _fail("Cannot decode " + path)
			var spoken: String = line[language]
			var rate := spoken.length() / stream.get_length()
			# One-word replies ("Да.") have a natural floor of about half a second, so the
			# characters-per-second floor only means something for real sentences.
			var short_reply := spoken.length() < 8
			if stream.get_length() < 0.6 or (short_reply and stream.get_length() > 2.0) \
					or (not short_reply and rate < 5.0) or rate > 26.0:
				return _fail("%s lasts %.1f s for %d characters" % [path, stream.get_length(), spoken.length()])
	for pack: String in Voices.BY_PACK:
		if not LevelStream.PACKS.has(pack):
			return _fail("Voice pack without a level pack: " + pack)
		for key: String in Voices.BY_PACK[pack]:
			if not keys.has(key):
				return _fail("Recording without a catalog line: " + key)

	# Every place has its bed, with a level for it, and the footsteps take turns.
	var trims: Dictionary = game_script.get_script_constant_map()["BED_TRIM"]
	for place in ["bunker", "wind"] + Trip.PACK_KEYS.slice(1):
		var bed := load("res://sound/%s.wav" % ("wind" if place == "wind" else "amb_" + place)) as AudioStreamWAV
		if bed == null or bed.loop_mode != AudioStreamWAV.LOOP_FORWARD or bed.get_length() < 8.0:
			return _fail("Ambience bed is missing or does not loop: " + place)
		if not trims.has(place):
			return _fail("No level trim for the bed " + place)
	for surface: String in SURFACES:
		for number in range(1, 4):
			var step := load("res://sound/%s_%d.wav" % [surface, number]) as AudioStreamWAV
			if step == null or step.get_length() < 0.3 or step.get_length() > 0.7:
				return _fail("Footstep %s_%d is missing or the wrong length" % [surface, number])

	# The player finds a line by its Russian source, in the active language.
	var voice := VoicePlayer.new()
	root.add_child(voice)
	await process_frame
	var sample: Dictionary = catalog[0]
	for language in ["ru", "en"]:
		TranslationServer.set_locale(language)
		var length := voice.say(sample.source)
		if length < 1.0 or not voice.speaking():
			return _fail("The line did not start in " + language)
		voice.stop()
		if voice.speaking():
			return _fail("The line did not stop in " + language)
	if voice.say("Реплика без записи") != 0.0 or voice.speaking():
		return _fail("A line without a recording must stay silent")
	# A bus added by script wires the Web audio graph into a loop and silences the game.
	if AudioServer.bus_count != 1:
		return _fail("Do not add audio buses at run time")
	var ducked := [false]
	voice.duck_changed.connect(func(): ducked[0] = true)
	voice.say(sample.source)
	for i in 30:
		await process_frame
	if not ducked[0] or voice.duck_db >= 0.0:
		return _fail("Speech must lower the ambience")
	voice.stop()
	for i in 40:
		await process_frame
	if not is_equal_approx(voice.duck_db, 0.0):
		return _fail("The ambience must come back after speech")
	print("Voice smoke passed: %d lines in two languages" % catalog.size())
	quit()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
