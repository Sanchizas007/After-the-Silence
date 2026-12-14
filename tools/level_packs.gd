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
		for resource: String in Levels.PACKS[key]:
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
	var html := FileAccess.open(DIR + "index.html", FileAccess.WRITE)
	html.store_string(shell.replace("__LEVEL_MANIFEST__", JSON.stringify(manifest)))
	html.close()
	quit()


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
