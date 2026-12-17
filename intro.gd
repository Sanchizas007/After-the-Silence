extends CanvasLayer

# The film that opens a new game: what happened to the world before the shelter
# hatch closed. It plays full screen over the menu, is voiced like every other
# cutscene, and can be skipped at any moment (the button, Esc or the pad's Start).
#
# The pictures, the sounds and the voice-over travel in their own "intro" pack,
# so the first load of the menu stays small. Each frame is a picture, the Russian
# source line (the English caption and the recording are found from it, see
# voice_player.gd) and, when the moment needs one, a sound: [sound, volume dB].

signal finished

const Palette = preload("res://ui_theme.gd")
const Voice = preload("res://voice_player.gd")
const Streams = preload("res://level_stream.gd")
const PAPER := Color("#eee5d5")
const AMBER := Color("#e4bb85")
const FADE_IN := 0.6
const FADE_OUT := 0.45
# A frame without a recording stays up about as long as it takes to read.
const READING_RATE := 13.0
const DRONE_DB := -14.0

const FRAMES := [
	["intro_hospital", "Харьков, осень 2029-го. Ирина работала диспетчером в больнице, а Максим каждый вечер ждал её у входа.", []],
	["intro_kitchen", "Война шла уже не первый год. Россия держала левый берег Днепра, взяла Беларусь под военный контроль и вошла в Прибалтику. НАТО остановило её на новой линии.", []],
	["intro_substation", "В российском тылу действовало подполье. Его радикальное крыло решило ударить по энергетике, и целые регионы остались без электричества.", ["intro_blast", -12.0]],
	["intro_evacuation", "На трёх атомных станциях начались аварии. Первую удалось остановить. На второй был выброс, и людей вывозили. На третьей авария стала тяжёлой, и зона эвакуации росла.", []],
	["intro_bulletins", "На четвёртое утро дежурный доложил о двух независимых подтверждениях возможного удара. Но оба сообщения восходили к одному предварительному наблюдению.", ["intro_alarm", -20.0]],
	["intro_command", "Командование приняло очередной обрыв связи за начало атаки и отдало приказ. Ошибку нашли, когда ракеты уже были в воздухе.", []],
	["intro_hatch", "Ответный удар остановить было нельзя. Максим давно подготовил убежище, и они с Ириной успели спуститься.", ["intro_flash", -10.0]],
	["intro_street", "Погасла электросеть, замолчала вся электроника. Остались дневной свет, огонь и бумага.", []],
	["intro_wall", "Они прожили под землёй около года. Отметки на стене стали календарём. К зиме 2030-го запасы почти кончились. Пора было выходить.", []],
]

var _picture := TextureRect.new()
var _band := ColorRect.new()
var _caption := Label.new()
var _status := Label.new()
var _retry := Button.new()
var _skip := Button.new()
var _voice := Voice.new()
var _effect := AudioStreamPlayer.new()
var _drone := AudioStreamPlayer.new()
var _streams := Streams.new()
var _index := -1
var _clock := 0.0
var _length := 0.0
var _playing := false
var _done := false


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	var black := ColorRect.new()
	black.color = Color("#05070a")
	black.size = Vector2(1280, 720)
	add_child(black)
	_picture.size = Vector2(1280, 720)
	_picture.pivot_offset = Vector2(640, 360)
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_picture.modulate.a = 0.0
	add_child(_picture)
	_band.position = Vector2(0, 575)
	_band.size = Vector2(1280, 145)
	_band.color = Color("#090e14d6")
	_band.modulate.a = 0.0
	add_child(_band)
	_caption.size = Vector2(1100, 125)
	_caption.add_theme_font_size_override("font_size", 26)
	_caption.add_theme_color_override("font_color", PAPER)
	_caption.add_theme_color_override("font_shadow_color", Color("#05070a"))
	_caption.add_theme_constant_override("shadow_outline_size", 3)
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_band.add_child(_caption)
	_caption.position = Vector2(90, 10)
	_status.size = Vector2(1280, 48)
	_status.position.y = 330
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_font_size_override("font_size", 22)
	_status.add_theme_color_override("font_color", AMBER)
	_status.text = "Загрузка…"
	add_child(_status)
	_retry.text = "Повторить"
	_retry.position = Vector2(535, 410)
	_retry.size = Vector2(210, 64)
	Palette.style_button(_retry, true)
	_retry.hide()
	add_child(_retry)
	_skip.text = "Пропустить"
	_skip.position = Vector2(1060, 17)
	_skip.size = Vector2(193, 57)
	_skip.focus_mode = Control.FOCUS_NONE
	Palette.style_button(_skip)
	_skip.pressed.connect(skip)
	add_child(_skip)
	add_child(_voice)
	add_child(_effect)
	_drone.volume_db = DRONE_DB
	add_child(_drone)
	add_child(_streams)
	_run.call_deferred()


func _run() -> void:
	await _streams.ensure("intro", self)
	_status.hide()
	if ResourceLoader.exists("res://sound/intro_drone.wav"):
		_drone.stream = load("res://sound/intro_drone.wav")
		_drone.play()
	_playing = true
	_next()


# The overlay interface LevelStream reports a download through.
func load_status(message: String) -> void:
	_status.text = message


func retry_download() -> void:
	load_status("Не удалось загрузить вступление. Проверьте соединение.")
	_retry.show()
	await _retry.pressed
	_retry.hide()


func _input(event: InputEvent) -> void:
	if _done:
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START):
		skip()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not _playing or _done:
		return
	_clock += delta
	var alpha := clampf(_clock / FADE_IN, 0.0, 1.0) * clampf((_length - _clock) / FADE_OUT, 0.0, 1.0)
	_picture.modulate.a = alpha
	_band.modulate.a = alpha
	# A slow push-in keeps a still picture alive.
	_picture.scale = Vector2.ONE * (1.0 + 0.055 * clampf(_clock / _length, 0.0, 1.0))
	if _clock >= _length:
		_next()


func _next() -> void:
	_index += 1
	if _index >= FRAMES.size():
		_finish()
		return
	var frame: Array = FRAMES[_index]
	_picture.texture = load("res://art/%s.png" % frame[0])
	_picture.scale = Vector2.ONE
	_picture.modulate.a = 0.0
	_caption.text = frame[1]
	var spoken := _voice.say(frame[1])
	var hold := spoken + 0.35 if spoken > 0.0 else maxf(3.5, str(frame[1]).length() / READING_RATE + 0.8)
	_clock = 0.0
	_length = FADE_IN + hold + FADE_OUT
	var sound: Array = frame[2]
	if not sound.is_empty() and ResourceLoader.exists("res://sound/%s.wav" % sound[0]):
		_effect.stream = load("res://sound/%s.wav" % sound[0])
		_effect.volume_db = sound[1]
		_effect.play()


# True while the film is on screen, for the tests.
func running() -> bool:
	return _playing and not _done


func skip() -> void:
	_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	_playing = false
	_voice.stop()
	_effect.stop()
	_drone.stop()
	hide()
	finished.emit()
	# Freeing the node also drops a pack download that is still in progress.
	queue_free()
