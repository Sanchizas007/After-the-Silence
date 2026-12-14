extends RefCounted

const ICONS := preload("res://art/items.png")
const WATER := preload("res://art/water.png")
const ITEMS := {
	&"water": ["Бутылка воды", "Запечатанная бутылка из аптеки. Под крышкой ещё звенят льдинки.", Rect2(0, 0, 0, 0)],
	&"lantern": ["Керосиновый фонарь", "Даёт тёплый свет рядом с Максимом.", Rect2(33, 280, 240, 465)],
	&"bandage": ["Бинт", "Рулон чистого бинта из домашней аптечки.", Rect2(305, 368, 301, 339)],
	&"thermos": ["Термос", "Вода, которую взяли перед выходом из убежища.", Rect2(655, 286, 208, 442)],
	&"map": ["Карта эвакуации", "Бумажная схема из больницы. Ирина отметила аптеку за соседним двором.", Rect2(877, 350, 352, 376)],
	&"food": ["Консервы", "Одна из трёх последних банок. Две остались на полке.", Rect2(1245, 389, 265, 306)],
}


static func title(id: StringName) -> String:
	return ITEMS[id][0]


static func description(id: StringName) -> String:
	return ITEMS[id][1]


static func icon(id: StringName) -> AtlasTexture:
	var result := AtlasTexture.new()
	result.atlas = WATER if id == &"water" else ICONS
	result.region = Rect2(Vector2.ZERO, WATER.get_size()) if id == &"water" else ITEMS[id][2]
	result.filter_clip = true
	return result
