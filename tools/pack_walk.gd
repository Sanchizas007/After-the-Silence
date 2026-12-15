extends SceneTree

# Store tight, independently decodable frames with the original render pivot.
const Sheet = preload("res://walk_sheet.gd")
const DIRECTIONS := ["north","northeast","east","southeast","south","southwest","west","northwest"]
const COUNTS := [32,16,16]
const SIZE := 448
const QUALITY := 0.87


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		return _fail("Expected a Blender render directory and output art directory")
	var source := args[0]
	var out := args[1]
	var files: Array[String] = []
	for actor in ["maxim","iryna"]:
		for level in COUNTS.size():
			for frame in COUNTS[level]:
				files.append("%s-%d-%02d.png" % [actor,level,frame])
	files.append_array(["maxim-idle.png","iryna-idle.png"])
	for direction in DIRECTIONS:
		var sheet := Sheet.new()
		for file in files:
			var path := source.path_join(direction).path_join(file)
			var frame := Image.load_from_file(path)
			if frame == null or frame.get_size() != Vector2i(SIZE,SIZE) or frame.get_format() != Image.FORMAT_RGBA8:
				return _fail("Invalid RGBA frame " + path)
			var box := frame.get_used_rect().grow(3)
			if box.size.y < 230 or not Rect2i(0,0,SIZE,SIZE).encloses(box):
				return _fail("Unexpected bounds %s in %s" % [box, path])
			var encoded := frame.get_region(box).save_webp_to_buffer(true, QUALITY)
			if encoded.is_empty():
				return _fail("Could not encode " + path)
			sheet.frames.append(encoded)
			sheet.origins.append(Vector2(box.position))
		var dest := out.path_join("footsteps_" + direction + ".res")
		if ResourceSaver.save(sheet, dest) != OK:
			return _fail("Could not write " + dest)
		print(direction, " ", FileAccess.open(dest, FileAccess.READ).get_length(), " bytes")
	for name in ["boot_contacts.gd", "head_pivots.gd"]:
		if DirAccess.copy_absolute(source.path_join(name),out.path_join(name)) != OK:
			return _fail("Missing " + name)
	quit()


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)
