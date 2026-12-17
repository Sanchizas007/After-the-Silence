extends Node

# Cutscene voice-over. The game stays text-only while you walk: a line is asked
# for only while an illustrated scene or a night still is on screen.
#
# The recording of a line is found by the SHA-1 of its Russian source (see
# tools/voice_catalog.py), so the file never depends on the English text. Lines
# with no recording stay silent.

const Index = preload("res://voice_index.gd")
const AMBIENCE := &"Ambience"
const LEVEL_DB := -2.0
# While somebody speaks the ambience steps back, then returns on its own.
const DUCK_DB := -9.0

# The story tests walk the game on fixed frame counts, so they run it silent;
# tests/voice_smoke.gd covers the recordings themselves.
static var enabled := true

var _player := AudioStreamPlayer.new()
var _duck: Tween


# Beds (wind, stove, drips) play on their own bus so speech can lower them
# without fighting the volume the scenes set for each place.
static func ensure_ambience_bus() -> int:
	var bus := AudioServer.get_bus_index(AMBIENCE)
	if bus == -1:
		AudioServer.add_bus()
		bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus, AMBIENCE)
		AudioServer.set_bus_send(bus, &"Master")
	return bus


static func key_of(source: String) -> String:
	return source.sha1_text().substr(0, 12)


func _ready() -> void:
	AudioServer.set_bus_volume_db(ensure_ambience_bus(), 0.0)
	_player.finished.connect(func(): _lower_ambience(0.0))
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


# Leaving the game (back to the menu) in the middle of a line must not leave the
# beds of the next game lowered.
func _exit_tree() -> void:
	if _duck:
		_duck.kill()
	AudioServer.set_bus_volume_db(ensure_ambience_bus(), 0.0)


func speaking() -> bool:
	return _player.playing


func stop() -> void:
	_player.stop()
	_lower_ambience(0.0)


func _lower_ambience(db: float) -> void:
	var bus := ensure_ambience_bus()
	if _duck:
		_duck.kill()
	_duck = create_tween()
	_duck.tween_method(func(value: float): AudioServer.set_bus_volume_db(bus, value), AudioServer.get_bus_volume_db(bus), db, 0.3)
