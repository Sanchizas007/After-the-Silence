extends RefCounted

const AUTO := 0
const COUNT := 4
const PLACES := ["Бункер", "Двор", "Аптека", "Трамвайные пути", "Жилой квартал", "Квартира", "Колонна", "Гостиница", "Разрушенный мост", "Пункт обогрева", "Насосная", "Кухня", "Причал", "Западный берег", "Ворота санатория", "Главный зал", "Медпункт", "Нижнее крыло", "Задний двор", "Насыпь", "Посёлок", "Станция", "Дежурная"]
var prefix: String


func _init(stem := "user://story-") -> void:
	prefix = stem


func read(slot: int) -> Dictionary:
	var file := ConfigFile.new()
	var path := prefix + str(slot) + ".cfg"
	if slot == AUTO and not FileAccess.file_exists(path):
		return legacy("user://bunker-v1.cfg") if prefix == "user://story-" else {}
	if file.load(path) != OK:
		return {}
	var encoded: Variant = file.get_value("story", "state", "")
	if not encoded is String or encoded.is_empty() or encoded.sha256_text() != file.get_value("story", "digest", ""):
		return {}
	var data: Variant = Marshalls.base64_to_variant(encoded)
	if not data is Dictionary or not data.has_all(["saved","day","place","notes","maxim","iryna","objective","version"]):
		return {}
	if data.version != 2 or not data.day in range(1, 13) or not data.place in range(PLACES.size()):
		return {}
	if not data.notes is Dictionary or not data.maxim is Vector2 or not data.iryna is Vector2:
		return {}
	return data


func write(slot: int, state: Dictionary) -> bool:
	var file := ConfigFile.new()
	var path := prefix + str(slot) + ".cfg"
	var data := state.duplicate(true)
	data.version = 2
	data.saved = Time.get_unix_time_from_system()
	data.date = Time.get_datetime_string_from_system(false, true).left(16)
	# ConfigFile text reorders dictionary keys. Keep the original order of
	# responses and notebook entries, including their StringName types.
	var encoded := Marshalls.variant_to_base64(data)
	file.set_value("story","state",encoded)
	file.set_value("story","digest",encoded.sha256_text())
	if file.save(path + ".tmp") != OK:
		return false
	return DirAccess.rename_absolute(path + ".tmp", path) == OK


func latest() -> Dictionary:
	var best := {}
	for slot in COUNT:
		var state := read(slot)
		if state.get("saved", -1) > best.get("saved", -1):
			best = state
	return best


# v1 only ever wrote a completed first outing, before or after sleep.
static func legacy(path: String) -> Dictionary:
	var old := ConfigFile.new()
	if old.load(path) != OK:
		return {}
	var notes: Variant = old.get_value("home", "notes", {})
	var bag: Variant = old.get_value("home", "bag", {})
	var day: int = old.get_value("home", "day", 0)
	if day not in [1,2] or not notes is Dictionary or not bag is Dictionary:
		return {}
	if not notes.has_all([&"book", &"stock", &"home"]) or not bag.has(&"water"):
		return {}
	if bag.has(&"map"):
		notes[&"map"] = "Ирина показала дорогу к аптеке на схеме эвакуации."
	if bag.has(&"food"):
		notes[&"shelf"] = "Взяли одну банку с полки."
	notes[&"water"] = "Взяли бутылку воды из аптеки."
	return {"legacy": true, "saved": 0, "date": "Первая вылазка", "day": day, "place": 0,
		"notes": notes, "signalled": old.get_value("home","signalled",false),
		"cans": old.get_value("home","cans",3)}
