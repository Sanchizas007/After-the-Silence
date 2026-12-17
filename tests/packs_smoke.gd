extends SceneTree

# Run against the exported Web PCK in build/web, outside the source tree.
func _initialize() -> void:
	TranslationServer.set_locale("en")
	if tr("Глава I   ·   Люк") != "Chapter I   ·   The Hatch" or tr("Номер шесть") != "Room six":
		return _fail("English catalog missing in initial Web pack")
	TranslationServer.set_locale("ru")
	if tr("Номер шесть") != "Номер шесть":
		return _fail("Russian fallback is unavailable")
	var stream = load("res://level_stream.gd")
	var dir := OS.get_cmdline_user_args()[0]
	var packs: Dictionary = stream.PACKS
	var mounted := []
	for key: String in packs:
		for name: String in packs:
			for source: String in stream.files(name):
				if ResourceLoader.exists("res://" + source) != mounted.has(name):
					return _fail("Unexpected availability before " + key + ": " + source)
		if not ProjectSettings.load_resource_pack(dir.path_join(key + ".pck"), false):
			return _fail("Mount failed: " + key)
		for source: String in stream.files(key):
			if load("res://" + source) == null:
				return _fail("Cannot decode " + source)
		mounted.append(key)
	print("Level packs passed: ", mounted)
	quit()


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
