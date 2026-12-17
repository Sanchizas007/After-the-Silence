extends SceneTree

const Levels = preload("res://level_stream.gd")
const DIR := "res://build/web/"


func _initialize() -> void:
	var manifest := {}
	for key: String in Levels.PACKS:
		var output := DIR + key + ".pck"
		var pack := PCKPacker.new()
		if pack.pck_start(output) != OK:
			return _fail(output)
		for resource: String in Levels.files(key):
			var config := ConfigFile.new()
			var path := "res://" + resource + ".import"
			if config.load(path) != OK:
				return _fail(path)
			# Mount just the Godot import remap and its baked texture/audio.
			var baked: String = config.get_value("remap", "path")
			for file: String in [path, baked]:
				if pack.add_file(file, file) != OK:
					return _fail(file)
		if pack.flush() != OK:
			return _fail(output)
		manifest[key] = FileAccess.get_sha256(output)
		print("%s.pck    %d bytes" % [key, FileAccess.open(output, FileAccess.READ).get_length()])
	var shell := FileAccess.get_file_as_string(DIR + "index.html")
	if not shell.contains("__LEVEL_MANIFEST__"):
		return _fail("Missing manifest in Web shell")
	if not shell.contains("__WEB_EN__"):
		return _fail("Missing Web localization placeholder")
	# Use the same translation catalog for Godot and the pre-engine UI.
	var catalog := load("res://locale/en.po") as Translation
	var web := {}
	for key in catalog.get_message_list():
		if shell.contains(key):
			web[key] = catalog.get_message(key)
	if not web.has("Загрузка игры"):
		return _fail("English Web text missing")
	var html := FileAccess.open(DIR + "index.html", FileAccess.WRITE)
	shell = shell.replace("__LEVEL_MANIFEST__", JSON.stringify(manifest))
	html.store_string(shell.replace("__WEB_EN__", JSON.stringify(web).replace("<", "\\u003c")))
	html.close()
	quit()


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
