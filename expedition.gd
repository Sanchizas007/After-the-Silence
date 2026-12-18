extends RefCounted

const WorldScale = preload("res://world_scale.gd")
# Story choices and observations persist across doors and overnight stops.
# Location IDs are persisted. Only append new values.
enum Place { BUNKER, COURT, SHOP, TRACKS, DISTRICT, FLAT, CONVOY, MOTEL, LANDING, SHELTER, CELLAR, GALLEY, JETTY, BANK, GATE, HALL, SICKROOM, WARD, YARD, RAILS, VILLAGE, PLATFORM, DUTY }
const PACK_KEYS := ["", "court", "shop", "tracks", "district", "flat", "convoy", "motel", "landing", "shelter", "cellar", "galley", "jetty", "bank", "gate", "hall", "sickroom", "ward", "yard", "rails", "village", "platform", "duty"]
const Crossing = preload("res://crossing.gd")
const Sanatorium = preload("res://sanatorium.gd")
const Station = preload("res://station.gd")
const DayThree = preload("res://day_three.gd")
const DayFour = preload("res://day_four.gd")
const COURT_SCALE := WorldScale.COURT
const SHOP_SCALE := WorldScale.SHOP
const TRACKS_SCALE := WorldScale.TRACKS
const LEGEND := {
	&"homes": [Vector2(72, 510), "В жилой квартал"],
	&"crossing": [Vector2(1572, 374), "К трамвайным путям"],
	&"return": [Vector2(54, 638), "Вернуться во двор"],
	&"stop": [Vector2(210, 655), "Прочесть листок"],
	&"tram": [Vector2(581, 388), "Заглянуть в вагон"],
	&"case": [Vector2(1120, 810), "Осмотреть чемодан"],
	&"booth": [Vector2(1509, 611), "Укрыться в диспетчерской"],
	&"home": [Vector2(247, 755), "Спуститься в бункер"],
	&"stairs": [Vector2(164, 350), "Прочесть объявление"],
	&"bench": [Vector2(401, 532), "Осмотреть варежку"],
	&"prints": [Vector2(706, 467), "Изучить следы"],
	&"front": [Vector2(999, 349), "К фонарю"],
	&"side": [Vector2(1360, 332), "Осмотреть посылку"],
	&"car": [Vector2(1452, 744), "Заглянуть в машину"],
	&"book": [Vector2(769, 509), "Прочесть журнал"],
	&"stock": [Vector2(1370, 339), "Постучать в подсобку"],
	&"water": [Vector2(1516, 347), "Взять воду"],
	&"shelf_fall": [Vector2(253, 548), "Проверить коробки"],
	&"fridge": [Vector2(177, 340), "Осмотреть холодильник"],
	&"out": [Vector2(830, 830), "Выйти во двор"],
	&"out_side": [Vector2(1430, 840), "Выйти через боковую дверь"],
}
var place := Place.BUNKER
var notes: Dictionary = {}
var signalled := false
var entered := false
var finished := false
var travelled := false
var day := 1


# Rooms of chapters II to IV share one lookup, so the engine never cares
# which module a location belongs to.
static func room(key: String) -> Dictionary:
	if Crossing.ROOMS.has(key):
		return Crossing.ROOMS[key]
	return Sanatorium.ROOMS[key] if Sanatorium.ROOMS.has(key) else Station.ROOMS[key]


static func point(id: StringName) -> Array:
	if Crossing.POINTS.has(id):
		return Crossing.POINTS[id]
	if Sanatorium.POINTS.has(id):
		return Sanatorium.POINTS[id]
	return Station.POINTS.get(id, [])


# Banner shown while the camera crosses to a new room.
static func title(key: String, day: int) -> String:
	if Station.ROOMS.has(key):
		return Station.title(key, day)
	if Sanatorium.ROOMS.has(key):
		return Sanatorium.title(key, day)
	return room(key).title


func arrive() -> Dictionary:
	if place >= Place.RAILS:
		return Station.arrive(PACK_KEYS[place], notes)
	if place >= Place.GATE:
		return Sanatorium.arrive(PACK_KEYS[place], notes)
	return Crossing.arrive(PACK_KEYS[place], notes)


func separated() -> bool:
	return place >= Place.CELLAR


func scale_factor() -> float:
	if place >= Place.LANDING:
		return room(PACK_KEYS[place]).scale
	if place == Place.BUNKER:
		return 1.0
	if place == Place.CONVOY:
		return DayFour.CONVOY_SCALE
	if place == Place.MOTEL:
		return DayFour.MOTEL_SCALE
	if place == Place.DISTRICT:
		return DayThree.DISTRICT_SCALE
	if place == Place.FLAT:
		return DayThree.FLAT_SCALE
	if place == Place.TRACKS:
		return TRACKS_SCALE
	return COURT_SCALE if place == Place.COURT else SHOP_SCALE


func has_water() -> bool:
	return notes.has(&"water")


func ready_to_return() -> bool:
	return has_water() and notes.has(&"book") and notes.has(&"stock")


func can_sleep() -> bool:
	return finished and place == Place.BUNKER and day == 1


func blizzard() -> bool:
	return day == 2 and notes.has(&"tram") and not notes.has(&"sheltered")


func objective() -> String:
	if place >= Place.RAILS:
		return Station.objective(PACK_KEYS[place], notes)
	if place >= Place.GATE:
		return Sanatorium.objective(PACK_KEYS[place], notes)
	if place >= Place.LANDING:
		return Crossing.objective(PACK_KEYS[place], notes)
	if place in [Place.CONVOY, Place.MOTEL]:
		return DayFour.objective(notes, place == Place.MOTEL)
	if day >= 3:
		if place == Place.TRACKS:
			return "Идите за остановку влево, к домам"
		return DayThree.objective(notes, place == Place.FLAT)
	if day == 2:
		if notes.has(&"sheltered"):
			return "Заночуйте в диспетчерской"
		if place == Place.BUNKER:
			if not notes.has(&"route"):
				return "Сверьте маршрут на столе"
			if not notes.has(&"supplies"):
				return "Проверьте полку с едой слева"
			if not notes.has(&"photos"):
				return "Снимите фотографии слева от люка"
			return "Поговорите у люка"
		if place == Place.COURT:
			return "К переходу справа от аптеки"
		if place == Place.SHOP:
			return "Выйдите во двор к переходу"
		if blizzard():
			return "Метель · В укрытие справа"
		return "Осмотрите вагон" if notes.has(&"stop") else "Прочтите листок на остановке"
	if finished:
		if place == Place.SHOP:
			return "Выйдите из аптеки"
		return "Отдохните на койке справа" if place == Place.BUNKER else "К спуску внизу слева"
	if place == Place.BUNKER:
		return "Поднимитесь на поверхность"
	if ready_to_return():
		return "К спуску внизу слева" if place == Place.COURT else "Выйдите через проём внизу"
	if place == Place.COURT:
		return "Дойдите до аптеки" if not entered else "Вернитесь в аптеку"
	if not notes.has(&"book"):
		return "Прочтите журнал у кассы"
	if not notes.has(&"stock"):
		return "Проверьте синюю дверь справа"
	return "Найдите воду у подсобки"


func targets(companion: Vector2) -> Dictionary:
	if place >= Place.RAILS:
		return Station.targets(PACK_KEYS[place], notes, companion, false)
	if place >= Place.GATE:
		return Sanatorium.targets(PACK_KEYS[place], notes, companion, false)
	if place >= Place.LANDING:
		return Crossing.targets(PACK_KEYS[place], notes, companion, not separated())
	if place in [Place.CONVOY, Place.MOTEL]:
		return DayFour.targets(notes, place == Place.MOTEL, companion)
	if place in [Place.DISTRICT, Place.FLAT]:
		return DayThree.targets(notes, place == Place.FLAT, companion)
	var names := [&"home", &"stairs", &"bench", &"prints", &"front", &"side", &"car"] if place == Place.COURT else [
		&"book", &"stock", &"water", &"shelf_fall", &"fridge", &"out", &"out_side"]
	if place == Place.COURT and day == 2:
		names.append(&"crossing")
	if place == Place.TRACKS:
		names = [&"stop", &"tram", &"case", &"booth"]
		if day == 2 and not notes.has(&"sheltered"):
			names.append(&"return")
		elif day == 3:
			names.append(&"homes")
	var targets := {&"iryna": [companion, "Поговорить с Ириной"]}
	for id: StringName in names:
		var label: String = LEGEND[id][1]
		if id == &"booth" and not blizzard():
			label = "Лечь спать" if day == 2 and notes.has(&"sheltered") else "Зайти в диспетчерскую"
		if id == &"home" and day == 2:
			label = "Проверить люк"
		if id == &"water" and has_water():
			label = "Осмотреть запас"
		if id == &"front" and entered:
			label = "Войти в аптеку"
		if id == &"side" and entered:
			label = "Служебный вход"
		if id == &"stock" and entered and not signalled:
			label = "Проверить подсобку"
		if id == &"book" and _can_leave_word():
			label = "Оставить весть для Нины"
		if id == &"stock" and signalled and notes.has(&"stock") and notes.has(&"bench") and not notes.has(&"message"):
			label = "Рассказать о варежке"
		targets[id] = [LEGEND[id][0] * scale_factor(), label]
	return targets


func _can_leave_word() -> bool:
	return not signalled and notes.has(&"bench") and notes.has(&"book") and not notes.has(&"message")


func _say(who: String, lines: Array, choices := {}, portrait := false) -> Dictionary:
	return {"who": who, "lines": lines, "choices": choices, "portrait": portrait}


func _enter(through: StringName, knock: bool) -> Dictionary:
	if not entered:
		signalled = knock
		entered = true
		notes[&"entry"] = "Мы постучали. За стеклом ответили двумя ударами." if knock else "Вошли тихо. В дальнем коридоре хлопнула дверь."
	return {"travel": Place.SHOP, "via": through}


func interact(id: StringName) -> Dictionary:
	if place == Place.MOTEL and notes.has(&"fifth"):
		if id == &"river_door":
			return Crossing.leave_inn(notes)
		if id == &"to_bridge":
			return {"travel": Place.LANDING, "via": id}
	if place >= Place.LANDING:
		var result: Dictionary
		if place >= Place.RAILS:
			result = Station.interact(PACK_KEYS[place], id, notes)
		elif place >= Place.GATE:
			result = Sanatorium.interact(PACK_KEYS[place], id, notes)
		else:
			result = Crossing.interact(PACK_KEYS[place], id, notes)
		if result.has("to"):
			return {"travel": PACK_KEYS.find(result.to), "via": id}
		return result
	if place == Place.FLAT and day == 4:
		if id == &"peephole":
			return DayFour.leave_flat(notes)
		if id == &"ring_road":
			return {"travel": Place.CONVOY, "via": id}
	if place in [Place.CONVOY, Place.MOTEL]:
		if place == Place.CONVOY and id == &"sign" and notes.has(&"transfer"):
			return {"travel": Place.MOTEL, "via": id}
		return DayFour.interact(id, notes, place == Place.MOTEL)
	if place == Place.TRACKS and day == 3 and id == &"homes":
		return {"travel": Place.DISTRICT, "via": id}
	if place in [Place.DISTRICT, Place.FLAT]:
		if id == &"upstairs" and place == Place.DISTRICT and notes.has(&"van"):
			return {"travel": Place.FLAT, "via": id}
		return DayThree.interact(id, notes, place == Place.FLAT)
	match id:
		&"crossing":
			if day == 2 and notes.has(&"route"):
				return {"travel": Place.TRACKS, "via": id}
			return {}
		&"return":
			if notes.has(&"sheltered"):
				return _say("Ирина", ["Слишком далеко. Останемся у путей."])
			if blizzard():
				return _say("Ирина", ["Заметает. Двор уже не видно. Давай к огоньку у трамвая, пока ещё различаем его."])
			return {"travel": Place.COURT, "via": id}
		&"stop":
			notes[id] = "У остановки нашли объявление об эвакуации. Санитарные машины собирали людей у вагона № 3072."
			return _say("Под красной ниткой", ["Листок пришит к расписанию. «Лежачих нести к передней двери вагона 3072. Дальше на машинах».", "Ирина: Я диктовала эти слова по телефону. Мне тогда сказали, что всех уже забрали."])
		&"tram":
			if not notes.has(&"stop"):
				return _say("Вагон № 3072", ["На ступеньке застыл след от колеса каталки. У знака остановки слева к столбу привязана бумажка."])
			if notes.has(id):
				return _say("Вагон № 3072", ["Внутри пусто. В окнах давно не осталось стёкол."])
			notes[id] = "В вагоне нашли бирку с инициалами диспетчера. Ирина узнала свой почерк."
			return _say("На поручне", ["На больничной бирке под слоем льда проступают буквы. Ирина трёт её варежкой.", "Ирина: Почерк мой. А вот эту строчку дописали потом. «Везём по двое».", "Максим: Ира, прячь лицо. Справа будка, там ещё целы окна."])
		&"case":
			if notes.has(id):
				return _say("Чемодан", ["Внутри остались одни детские рисунки. Ирина защёлкивает замок."])
			notes[id] = "В чемодане под рисунками нашли моток бечёвки. Положили в карман."
			return _say("Под снегом", ["Замок поддался. На верхнем рисунке зелёный автобус. В каждом окне по лицу.", "Максим: Бечёвку возьму. Рисунки оставлю здесь, под крышкой."])
		&"booth":
			if day == 3:
				return _say("Диспетчерская", ["Ирина: Две вмятины на одеяле. Как будто нас тут снегом обвело.", "Максим: Оставим его сухим. Вдруг кто-то придёт сегодня."], {}, true)
			if notes.has(&"sheltered"):
				return _say("Диспетчерская", ["Ирина: Я нашла одеяло под столом. Пахнет машинным маслом.", "Максим: Дай сюда край. Я посижу у двери. Разбужу тебя, когда рассветёт."], {"Спать до утра": &"sleep", "Ещё осмотреться": &"cancel"}, true)
			if not blizzard():
				return _say("Диспетчерская", ["На стене висят десятки путевых листов. Ирина перелистывает их. Без номера машины или вагона здесь можно просидеть до темноты."], {}, true)
			var repair := "Максим стягивает ручки двери бечёвкой из чемодана. Наконец можно расслышать друг друга." if notes.has(&"case") else "Ветер толкает дверь. Максим упирается в неё спиной, пока Ирина ищет нужный лист."
			notes[&"sheltered"] = "Переждали метель. В путевом листе от вагона 3072 есть подпись о приёме двух больных у старой переправы. Дальше идти вдоль путей."
			return _say("Диспетчерская", [repair, "Ирина: Нашла. Вагон 3072, первый рейс. Двоих приняли на западном берегу. Смотри, здесь расписались.", "Максим: А остальные?", "Ирина: Дальше лист вырван.", "Через час за окном снова проступили рельсы. Ирина перенесла дорогу к переправе в тетрадь."], {}, true)
		&"home":
			if day >= 2:
				return _say("Ирина", ["Люк закрыт. Снег уже забил ручку. Пойдём, Макс."])
			return {"travel": Place.BUNKER, "via": &"home"}
		&"out", &"out_side":
			return {"travel": Place.COURT, "via": id}
		&"stairs":
			notes[id] = "Объявление у подъезда. В аптеке ведут список тех, кого ещё ищут."
			return _say("Листок под стеклом", ["«Шукаєте рідних? Запишіть імена в аптеці». Внизу от руки дописано, что журнал лежит у кассы.", "Ирина: У нас в приёмном тоже был такой. Потом кончилась бумага."])
		&"bench":
			notes[id] = "В красной варежке записка Сони для мамы. Их увели к старой переправе. Вторую варежку Соня привяжет к перилам."
			return _say("Правая варежка", ["Её прихватило льдом за манжету. Внутри сложенный вчетверо автобусный билет.", "«Мам, нас с Зоей забрали к старой переправе. Вторую привяжу к перилам. Соня».", "Ирина: Положи обратно. Вдруг она всё-таки придёт читать."])
		&"prints":
			notes[id] = "Одни свежие следы между скамейкой и аптекой. Левый ботинок без каблука."
			return _say("Следы", ["Цепочка ведёт от подъезда к аптеке. На правом следе видны рубцы каблука. На левом — только носок и край подошвы.", "Максим: Наши следы у спуска уже замело. А тут даже рубец на подошве виден."])
		&"car":
			notes[id] = "У машины осталась табличка эвакуационного рейса. На запад везли пациентов больницы."
			var clue := "Ирина: Смотри, номер совпадает с нашей схемой. Это рейс из моей больницы." if notes.has(&"map") else "Ирина: Я выписывала эти таблички в больнице. Так отмечали машины с лежачими."
			return _say("Под лобовым стеклом", ["На обороте детского рисунка наспех выведено «Пацієнти. Західний маршрут».", clue])
		&"front":
			if entered:
				return _enter(id, signalled)
			notes[id] = "Фонарь у входа зажгли недавно. На стекле изнутри отпечаток ладони."
			return _say("У входа в аптеку", ["На стекле изнутри след ладони. Под ручкой ещё тают капли.", "Ирина: Если там кто-то есть, дай знать, что мы идём."], {
				"Постучать и войти": &"knock", "Войти тихо": &"quiet", "Отойти": &"cancel"})
		&"side":
			if entered:
				return _enter(id, signalled)
			notes[id] = "У служебного входа посылка для Нины Коваль. В коробке осталась только бумага."
			return _say("Служебный вход", ["На размокшей посылке имя «Ніна Коваль». На замке нет дужки.", "Ирина: Отсюда нас не увидят. Можно вернуться и постучать у фонаря."], {
				"Войти тихо": &"side_quiet", "Отойти": &"cancel"})
		&"knock", &"quiet", &"side_quiet":
			return _enter(&"side" if id == &"side_quiet" else &"front", id == &"knock")
		&"fridge":
			notes[id] = "Внутри пусто. На стекле указано, где взять воду."
			return _say("Стекло холодильника", ["На полках пусто. Поперёк стекла восковым карандашом написано «Вода біля синіх дверей».", "Ирина: Узнаю почерк. Нина раньше приносила нам списки из аптеки."])
		&"shelf_fall":
			if notes.has(id):
				return _say("Под стеллажом", ["Под картоном только битое стекло."])
			notes[id] = "Под стеллажом нашёлся бинт в сухой упаковке."
			return _say("Бинт", ["Ирина: Бинт сухой. Возьму его. А эти коробки оставь, они насквозь промокли."])
		&"book":
			if _can_leave_word():
				notes[&"message"] = "Переписали Сонину записку в журнал для Нины. Оригинал остался на скамейке."
				return _say("Журнал", ["Ирина переписывает Сонины слова напротив фамилии Коваль. Вместо закладки подкладывает под страницу карандаш."])
			notes[id] = "Нина Коваль ищет дочь Соню. Последний рейс с пациентами ушёл на запад, к старой переправе."
			return _say("Журнал у кассы", ["Слева «Уехали», справа «Кто ждёт». Напротив имени Сони Коваль одна и та же подпись почти на каждой странице. Нина. Мама.", "Ирина: Это наш последний рейс. Отсюда их увезли на запад, к старой переправе.", "На полях свежая приписка. «Оставляю свет у входа. Воду берите по одной»."])
		&"stock":
			if not signalled:
				notes[id] = "Через чёрный ход недавно ушла женщина. У дальней двери мокрый след ботинка без каблука."
				return _say("За синей дверью", ["Из щели тянет сквозняком. В глубине коридора бьётся о косяк наружная дверь. На коврике свежий мокрый след без каблука.", "Ирина: Кружка на кассе ещё тёплая. Похоже, мы её спугнули."])
			return _nina()
		&"water":
			if has_water():
				return _say("У подсобки", ["Ирина: Мы уже взяли свою. Оставь другим."])
			notes[id] = "Нашли запечатанную бутылку воды. На завтра хватит, если растопить лёд."
			return _say("Вода", ["Максим: Кольцо на крышке целое. Беру одну, как просили. Остальные пусть стоят."])
		&"give":
			if notes.has(&"shelf") and not notes.has(&"food"):
				notes[&"food"] = "Оставили Нине банку консервов. Она подсказала путь к мосту вдоль трамвайных путей."
			return _say("Нина", ["Я разделю. Половину ей, когда вернётся.", "Пойдёте к переправе — держитесь трамвайных путей. Там за домами ветер тише."], {}, true)
		&"iryna":
			return _say("Ирина", [_hint()])
		&"cancel":
			return {}
	return {}


func _nina() -> Dictionary:
	var first := not notes.has(&"stock")
	notes[&"stock"] = "Нина жжёт керосин по вечерам, чтобы Соня узнала дорогу домой."
	var lines := []
	if first:
		lines.append("Я услышала, как вы стучали. Вы из больницы? Ира, ты?")
		lines.append("Каждый вечер выношу фонарь на крыльцо. Мы с Соней договорились. Пока я здесь, у двери будет свет.")
	if notes.has(&"bench") and not notes.has(&"message"):
		notes[&"message"] = "Передали Нине слова Сони. Теперь она знает про варежку на перилах."
		lines.append("Ирина: Нина, на скамейке красная варежка. Соня оставила вам записку. Вторую ищите на перилах у переправы.")
		lines.append("Нина: Я её видела из окна. Думала, опять чья-то тряпка. Сама ведь ей штопала большой палец.")
	elif not notes.has(&"message"):
		lines.append("Соня всегда ждала меня на лавке у подъезда. Поглядите там, когда пойдёте назад.")
	else:
		lines.append("Я подожду, пока стихнет. Хочу прочитать сама.")
	var choices := {}
	if notes.has(&"shelf") and not notes.has(&"food"):
		choices = {"Попрощаться": &"cancel", "Оставить консервы": &"give"}
	return _say("Нина", lines, choices, true)


func _hint() -> String:
	if day == 3:
		return "Видишь дома за поворотом? Там был магазин. Если повезёт, в подвале ещё что-то осталось."
	if day == 2:
		if notes.has(&"sheltered"):
			return "Я помню этих двоих. Никто не хотел их везти. Тяжёлые. А кто-то всё-таки взял."
		if place == Place.TRACKS:
			return "К огоньку справа. Не отставай." if blizzard() else "Давай сверим номер на остановке с номером вагона."
		return "За аптекой справа есть переход. За ним пути. По ним выйдем к остановке."
	if ready_to_return():
		if notes.has(&"bench") and not notes.has(&"message"):
			return "Давай передадим Нине слова Сони." if signalled else "Давай перепишем слова Сони в журнал у кассы."
		return "Спуск внизу слева, за скамейкой. Мы обещали друг другу вернуться засветло."
	if place == Place.COURT:
		return "Вон аптека, над крыльцом крест. А на ступеньке горит настоящий огонь."
	if not notes.has(&"book"):
		return "Посмотри в журнал у кассы. У нас в приёмном такие вели для родных."
	return "Синяя дверь справа, там же стоят бутылки. Только не шуми."
