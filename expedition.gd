extends RefCounted

# Chapter I, first outing. Observations persist across both doors and
# repeat visits. The backpack remains the sole authority for supplies.
enum Place { BUNKER, COURT, SHOP }
const Backpack = preload("res://backpack.gd")
const COURT_SCALE := 1.32
const SHOP_SCALE := 1.04
const LEGEND := {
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
var bag: Backpack


func _init(inventory: Backpack) -> void:
	bag = inventory


func scale_factor() -> float:
	if place == Place.BUNKER:
		return 1.0
	return COURT_SCALE if place == Place.COURT else SHOP_SCALE


func has_water() -> bool:
	return bag.contains(&"water")


func ready_to_return() -> bool:
	return has_water() and notes.has(&"book") and notes.has(&"stock")


func objective() -> String:
	if finished:
		return "Первая вылазка завершена"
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
	var names := [&"home", &"stairs", &"bench", &"prints", &"front", &"side", &"car"] if place == Place.COURT else [
		&"book", &"stock", &"water", &"shelf_fall", &"fridge", &"out", &"out_side"]
	var targets := {&"iryna": [companion, "Поговорить с Ириной"]}
	for id: StringName in names:
		var label: String = LEGEND[id][1]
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
	match id:
		&"home":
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
			var clue := "Ирина: Смотри, номер совпадает с нашей схемой. Это рейс из моей больницы." if bag.contains(&"map") else "Ирина: Я выписывала эти таблички в больнице. Так отмечали машины с лежачими."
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
			bag.grant(&"bandage")
			notes[id] = "Под стеллажом нашёлся бинт в сухой упаковке."
			return _say("Бинт", ["Картон размок, а внутри сухо. Ирина проверяет шов на упаковке бинта и кладёт его в рюкзак."])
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
				return _say("У подсобки", ["Свою бутылку мы уже взяли. Остальное оставим тем, кто придёт следом."])
			bag.grant(&"water")
			notes[id] = "Нашли запечатанную бутылку воды. На завтра хватит, если растопить лёд."
			return _say("Вода", ["Под крышкой целое кольцо. Внутри подрагивает тонкая корка льда. Максим прячет бутылку под куртку."])
		&"give":
			if bag.contains(&"food") and not notes.has(&"food"):
				bag.take_one(&"food")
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
	if bag.contains(&"food") and not notes.has(&"food"):
		choices = {"Попрощаться": &"cancel", "Оставить консервы": &"give"}
	return _say("Нина", lines, choices, true)


func _hint() -> String:
	if ready_to_return():
		if notes.has(&"bench") and not notes.has(&"message"):
			return "Давай передадим Нине слова Сони." if signalled else "Давай перепишем слова Сони в журнал у кассы."
		return "Спуск внизу слева, за скамейкой. Мы обещали друг другу вернуться засветло."
	if place == Place.COURT:
		return "Вон аптека, над крыльцом крест. А на ступеньке горит настоящий огонь."
	if not notes.has(&"book"):
		return "Посмотри в журнал у кассы. У нас в приёмном такие вели для родных."
	return "Синяя дверь справа, там же стоят бутылки. Только не шуми."
