extends RefCounted

# Номера для игрока начинаются с единицы. В каждой строке десять уровней.
const ACTIVE_COUNT := 200
const RHYTHM := [
	"EEEEEEEEEE", "EEEEEEMEEE", "EMEHEHEMVE", "EMVEMHMVEE",
	"MEHEMHEMEE", "HMEMEHMHEH", "MEMEEVEMEE", "EMVEVEVEME",
	"MEHMEHMHME", "EHEVEHMEEE", "HEMHEMMEVE", "HMHEEMVEHE",
	"HVEMHEHEME", "MHMEMVEHME",
	"EEHEHMEVEV", "EEEHMEMEME", "VEHEHVEMEM", "EMHEMHEEME",
	"EMEEVEVEHE", "MEEVEHEEME",
]
const LESSONS := {
	1: "launch", 2: "charges", 3: "reserve", 5: "extra_slot",
	8: "hidden", 14: "pair", 20: "pick", 30: "shuffle",
	40: "timer", 55: "triple", 70: "deep_queue",
}
# Увеличиваем границу только вместе с переносом проверенных пакетов.
const REVISED_THROUGH := 200
const NEW_LESSONS := {
	1:"launch", 2:"charges", 3:"reserve", 5:"extra_slot", 8:"hidden", 11:"pick",
	14:"pair", 30:"durability", 40:"keys", 41:"timer", 50:"triple",
	55:"gates", 65:"deep_queue", 70:"generators", 85:"hidden_blocks", 100:"snake",
	110:"quad", 120:"walls", 140:"egg_boxes", 160:"quint", 171:"pipes", 200:"ice",
}
# Подарок и проба бустера проходят перед основным уроком карты.
const BONUS_LESSONS := {"shuffle": 14}


static func lesson_at(number: int, through := REVISED_THROUGH) -> String:
	return (NEW_LESSONS if number <= through else LESSONS).get(number, "")


static func unlock_at(lesson: String, through := REVISED_THROUGH) -> int:
	var planned: int = BONUS_LESSONS.get(lesson, NEW_LESSONS.find_key(lesson))
	return planned if planned <= through else LESSONS.find_key(lesson)


const SECONDS := {41: 150, 61: 115, 81: 120, 101: 120, 119: 100, 139: 130, 159: 110, 179: 108, 199: 150}
const TIERS := {"E": 0, "M": 0, "H": 1, "V": 2}
const CRYSTALS := {"E": 0, "M": 0, "H": 1, "V": 2}

# Доля скрытых среди одиночных панд за первым рядом. Диапазон связок включительный.
const PROFILES := {
	"E": {"caps": [14, 18, 22], "spread": 0.75, "hidden": [0.0, 0.15], "links": [0, 2], "target": 0.85},
	"M": {"caps": [16, 21, 26], "spread": 0.55, "hidden": [0.10, 0.25], "links": [1, 3], "target": 0.65},
	"H": {"caps": [19, 25, 30], "spread": 0.40, "hidden": [0.20, 0.35], "links": [2, 5], "target": 0.40},
	"V": {"caps": [22, 28, 35], "spread": 0.30, "hidden": [0.25, 0.45], "links": [3, 7], "target": 0.20},
}

static func count_levels() -> int:
	return RHYTHM.size() * 10

static func describe(number: int) -> Dictionary:
	if number < 1 or number > count_levels():
		return {}
	var index := number - 1
	@warning_ignore("integer_division")
	var difficulty: String = RHYTHM[index / 10][index % 10]
	return {
		"number": number,
		"difficulty": difficulty,
		"lesson": lesson_at(number),
		"seconds": SECONDS.get(number, 0),
		"crystals": 1 if SECONDS.has(number) else CRYSTALS[difficulty],
		"variants": 1 if number <= 3 else 4,
	}
