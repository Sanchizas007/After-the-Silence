extends Resource

# The whole sheet stays compressed. Each walker keeps a bounded texture cache,
# so changing heading never allocates a 3000-pixel atlas on the phone.
@export var frames: Array[PackedByteArray] = []
@export var origins := PackedVector2Array()


func decode(index: int) -> Image:
	var image := Image.new()
	var error := image.load_webp_from_buffer(frames[index])
	if error != OK:
		push_error("Invalid walk frame %d" % index)
		return null
	image.fix_alpha_edges()
	image.generate_mipmaps()
	return image
