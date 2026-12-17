extends Node

# Cutscene voice-over. The game stays text-only while you walk: a line is asked
# for only while an illustrated scene or a night still is on screen.
#
# The recording of a line is found by the SHA-1 of its Russian source (see
# tools/voice_catalog.py), so the file never depends on the English text. Lines
# with no recording stay silent.
#
# Do not add audio buses at run time. In the Web export a bus created by script
# is wired into the browser's audio graph in a loop (Master -> new bus -> Master)
# and the whole game goes silent. Speech lowers the ambience through `duck_db`
# instead, which the scene adds to the volume of its bed.

signal duck_changed

const Index = preload("res://voice_index.gd")
const LEVEL_DB := -2.0
# While somebody speaks the ambience steps back, then returns on its own.
const DUCK_DB := -9.0

# The story tests walk the game on fixed frame counts, so they run it silent;
# tests/voice_smoke.gd covers the recordings themselves.
static var enabled := true

# How far the ambience is lowered right now, in dB (0 when nobody speaks).
var duck_db := 0.0:
	set(value):
		duck_db = value
		duck_changed.emit()

var _player := AudioStreamPlayer.new()
var _duck: Tween


static func key_of(source: String) -> String:
	return source.sha1_text().substr(0, 12)


func _ready() -> void:
	_player.finished.connect(_lower_ambience.bind(0.0))
	add_child(_player)


# Plays the recording of a Russian source line in the current language and
# returns its length in seconds, or 0.0 when there is none.
func say(source: String) -> float:
	stop()
	if not enabled:
		return 0.0
	var key := key_of(source)
	var english := TranslationServer.get_locale() == "en"
	var path := "res://voice/%s/%s.mp3" % ["en" if english else "ru", key]
	if not Index.GAIN.has(key) or not ResourceLoader.exists(path):
		return 0.0
	var stream: AudioStream = load(path)
	_player.stream = stream
	_player.volume_db = Index.GAIN[key][int(english)] + LEVEL_DB
	_player.play()
	_lower_ambience(DUCK_DB)
	return stream.get_length()


func speaking() -> bool:
	return _player.playing


func stop() -> void:
	_player.stop()
	_lower_ambience(0.0)


func _lower_ambience(db: float) -> void:
	if _duck:
		_duck.kill()
	if not is_inside_tree():
		duck_db = 0.0
		return
	_duck = create_tween()
	_duck.tween_property(self, "duck_db", db, 0.3)
