class_name Progress

# Прогресс игрока. Уровни проходятся строго по порядку:
# пройденные закрыты, открыт только следующий за ними.

const PATH := "user://progress.cfg"
const SHOP_FROM := 15
const SPEED_FROM := SHOP_FROM
const SPEED_TRIAL_SECONDS := 30 * 60
const SPEED_PRICE := 200
enum SpeedAccess { LOCKED, READY, TRIAL, EXPIRED, OWNED }

const WEB_KEY := "clone-game.progress"
const REVISION_KEY := "revision"

# Сколько монет даём за пройденный уровень.
const LEVEL_REWARD := 40
const DAILY_REWARDS_FROM := 10
# Порядок значков в календаре и выдача берутся из одной таблицы.
const DAILY_REWARDS := [
	{"coins": 200}, {"slot": 1}, {"lives": 1}, {"speed": 30},
	{"coins": 500}, {"shuffle": 1, "pick": 1}, {"coins": 1000, "lives": 2},
]

# Жизни: проигрыш или выход из уровня стоит одной, без жизней играть нельзя.
const MAX_LIVES := 5
const LIFE_SECONDS := 24 * 60 * 60  # за сколько восстанавливается одна жизнь (сутки)
const FREE_LEVELS := 1         # на обучении (первом уровне) жизни не тратятся
const LIFE_PRICE := 500
const LIFE_PACKS := {1: LIFE_PRICE, 5: 2000, 10: 3500}
const BOOSTER_PRICES := {"slot": 300, "pick": 500, "shuffle": 600}
const BOOSTER_GIFT_AMOUNT := 3

const MUSIC_VOLUME := "music_volume"
const EFFECTS_VOLUME := "effects_volume"
static var test_config: ConfigFile


# У старых профилей без ползунков остаётся прежняя громкость.
static func volume(key: String) -> int:
	return clampi(load_config().get_value("progress", key, 100), 0, 100)


# Сколько уровней пройдено. Он же — номер (с нуля) единственного открытого уровня.
static func completed() -> int:
	return read("campaign_completed")


# Прогресс и обе валюты сохраняем вместе, даже если окно победы сразу закроют.
# Отметка каждой награды остаётся после сброса и допускает любой порядок в тесте.
static func complete(index: int) -> bool:
	var campaign := preload("res://scripts/campaign.gd")
	var cfg := load_config()
	if index < 0 or index >= campaign.ACTIVE_COUNT or index != cfg.get_value("progress", "campaign_completed", 0):
		return false
	var number := index + 1
	var key := "campaign_reward_%d" % number
	var first := not cfg.has_section_key("progress", key)
	cfg.set_value("progress", "campaign_completed", number)
	if first:
		cfg.set_value("progress", key, 1)
		for balance in ["coins", "coins_to_show"]:
			cfg.set_value("progress", balance, cfg.get_value("progress", balance, 0) + LEVEL_REWARD)
		var gems: int = campaign.describe(number).crystals
		if gems > 0:
			cfg.set_value("progress", "crystals", cfg.get_value("progress", "crystals", 0) + gems)
	save_config(cfg)
	return first


# Номер следующей раскладки сохраняется и при перезагрузке страницы.
static func take_layout_variant(index: int, count: int) -> int:
	var cfg := load_config()
	var key := "campaign_layout_%d" % index
	var variant := posmod(int(cfg.get_value("progress", key, 0)), count)
	cfg.set_value("progress", key, (variant + 1) % count)
	save_config(cfg)
	return variant


# Дата устройства. Пропущенные дни не сдвигают цикл, откат даты
# не позволяет получить награду повторно.
static func daily_date() -> int:
	var date := Time.get_date_dict_from_system()
	return date.year * 10000 + date.month * 100 + date.day


static func daily_status(cfg: ConfigFile) -> Dictionary:
	var today := daily_date()
	var last := int(cfg.get_value("progress", "daily_date", 0))
	var count := int(cfg.get_value("progress", "daily_count", 0))
	var available := int(cfg.get_value("progress", "campaign_completed", 0)) + 1 >= DAILY_REWARDS_FROM and today > last
	var collected := count % DAILY_REWARDS.size()
	if count > 0 and not available and collected == 0:
		collected = DAILY_REWARDS.size()
	return {"today": today, "available": available, "collected": collected}


# Номер нажатой карточки сверяем повторно на случай смены даты или двойного тапа.
static func claim_daily(day := 0) -> Dictionary:
	var cfg := refill()
	var status := daily_status(cfg)
	if not status.available or (day != 0 and day != status.collected + 1):
		return {}
	var gift: Dictionary = DAILY_REWARDS[status.collected]
	for item in gift:
		var amount: int = gift[item]
		match item:
			"lives":
				add_lives(cfg, amount)
			"speed":
				add_speed_minutes(cfg, amount)
			"coins":
				increment(cfg, "coins", amount)
			"slot", "shuffle", "pick":
				increment(cfg, booster_key("boosters", item), amount)
	cfg.set_value("progress", "daily_date", status.today)
	increment(cfg, "daily_count", 1)
	save_config(cfg)
	return gift


static func increment(cfg: ConfigFile, key: String, amount: int) -> void:
	cfg.set_value("progress", key, int(cfg.get_value("progress", key, 0)) + amount)


# До первого запуска сохраняем минуты вместе с пробой. После пробы подарок действует сразу.
static func add_speed_minutes(cfg: ConfigFile, minutes: int) -> void:
	match speed_access(cfg):
		SpeedAccess.LOCKED, SpeedAccess.READY:
			increment(cfg, "speed_minutes", minutes)
		SpeedAccess.TRIAL:
			increment(cfg, "speed_trial_until", 60 * minutes)
		SpeedAccess.EXPIRED:
			cfg.set_value("progress", "speed_trial_until", now() + 60 * minutes)
			cfg.set_value("progress", "belt_speed_mode", 2)


static func speed_minutes(cfg: ConfigFile = null) -> int:
	if cfg == null:
		cfg = load_config()
	var trial := SPEED_TRIAL_SECONDS / 60 if cfg.get_value("progress", "speed_trial_until", 0) == 0 else 0
	return int(cfg.get_value("progress", "speed_minutes", 0)) + trial


static func crystals() -> int:
	return read("crystals")


# Конец пробы сохраняем даже после истечения срока и сброса прохождения.
# У купивших ускорение до появления пробы сохраняется постоянный доступ.
static func speed_access(cfg: ConfigFile = null) -> SpeedAccess:
	if cfg == null:
		cfg = load_config()
	if cfg.get_value("progress", "speed_boost", 0) != 0:
		return SpeedAccess.OWNED
	var until := int(cfg.get_value("progress", "speed_trial_until", 0))
	if until > now():
		return SpeedAccess.TRIAL
	if int(cfg.get_value("progress", "campaign_completed", 0)) + 1 < SPEED_FROM:
		return SpeedAccess.LOCKED
	if until > 0 and int(cfg.get_value("progress", "speed_minutes", 0)) == 0:
		return SpeedAccess.EXPIRED
	return SpeedAccess.READY


static func has_speed_boost() -> bool:
	return speed_access() == SpeedAccess.OWNED


static func can_use_speed_boost() -> bool:
	return speed_access() in [SpeedAccess.OWNED, SpeedAccess.TRIAL]


static func speed_boost_enabled() -> bool:
	return can_use_speed_boost() and read("belt_speed_mode") != 1


static func set_speed_boost_enabled(enabled: bool) -> void:
	write("belt_speed_mode", 2 if enabled else 1)


static func start_speed_trial() -> bool:
	var cfg := load_config()
	if speed_access(cfg) != SpeedAccess.READY:
		return false
	cfg.set_value("progress", "speed_trial_until", now() + 60 * speed_minutes(cfg))
	cfg.set_value("progress", "speed_minutes", 0)
	cfg.set_value("progress", "belt_speed_mode", 2)
	save_config(cfg)
	return true


static func buy_speed_boost() -> bool:
	var cfg := load_config()
	var balance := int(cfg.get_value("progress", "crystals", 0))
	if speed_access(cfg) != SpeedAccess.EXPIRED or balance < SPEED_PRICE:
		return false
	cfg.set_value("progress", "crystals", balance - SPEED_PRICE)
	cfg.set_value("progress", "speed_boost", 1)
	cfg.set_value("progress", "belt_speed_mode", 2)
	save_config(cfg)
	return true


static func coins() -> int:
	return read("coins")


# Сколько недавно полученных монет ещё не показано на главном экране (и забывает о них).
static func take_coins_to_show() -> int:
	var cfg := load_config()
	var amount := int(cfg.get_value("progress", "coins_to_show", 0))
	if amount > 0:
		cfg.set_value("progress", "coins_to_show", 0)
		save_config(cfg)
	# Пока игрок остаётся в уровнях, часть награды уже могла уйти на бустеры.
	return mini(amount, int(cfg.get_value("progress", "coins", 0)))


# Бустеры (id из BoosterBar.KINDS): сколько есть и выдан ли уже первый в подарок.
# У «+1 места» ключи без суффикса — так он сохранялся, когда был единственным.
static func boosters(id: String) -> int:
	return read(booster_key("boosters", id))


static func use_booster(id: String) -> void:
	write(booster_key("boosters", id), maxi(boosters(id) - 1, 0))


static func booster_price(id: String) -> int:
	return BOOSTER_PRICES.get(id, 0)


# Сумму проверяем в момент покупки. Баланс и заряд сохраняем вместе.
static func buy_booster(id: String) -> bool:
	var price := booster_price(id)
	if price <= 0:
		return false
	var cfg := load_config()
	var balance := int(cfg.get_value("progress", "coins", 0))
	if balance < price:
		return false
	var key := booster_key("boosters", id)
	cfg.set_value("progress", "coins", balance - price)
	cfg.set_value("progress", key, int(cfg.get_value("progress", key, 0)) + 1)
	save_config(cfg)
	return true


static func booster_gift_taken(id: String) -> bool:
	return read(booster_key("booster_gift", id)) == 1


static func take_booster_gift(id: String) -> void:
	var cfg := load_config()
	var gift_key := booster_key("booster_gift", id)
	if cfg.get_value("progress", gift_key, 0) == 1:
		return
	var count_key := booster_key("boosters", id)
	var count := int(cfg.get_value("progress", count_key, 0))
	cfg.set_value("progress", gift_key, 1)
	cfg.set_value("progress", count_key, count + BOOSTER_GIFT_AMOUNT)
	save_config(cfg)


static func booster_key(key: String, id: String) -> String:
	return key if id == "slot" else key + "_" + id


# Сохраняем старый счётчик потерь. Купленный сверх пяти запас тратится первым.
# lives_since — когда началось восстановление следующей жизни.
static func lives() -> int:
	var cfg := refill()
	return MAX_LIVES - int(cfg.get_value("progress", "lives_lost", 0)) + int(cfg.get_value("progress", "extra_lives", 0))


static func lose_life(level_index: int) -> void:
	if level_index < FREE_LEVELS:
		return
	var cfg := refill()
	var extra := int(cfg.get_value("progress", "extra_lives", 0))
	if extra > 0:
		cfg.set_value("progress", "extra_lives", extra - 1)
		save_config(cfg)
		return
	var lost := int(cfg.get_value("progress", "lives_lost", 0))
	if lost == 0:
		cfg.set_value("progress", "lives_since", now())
	cfg.set_value("progress", "lives_lost", mini(lost + 1, MAX_LIVES))
	save_config(cfg)


# Быстрая покупка из меню только восполняет недостающую жизнь.
static func buy_life() -> bool:
	return buy_lives(1, true)


static func buy_lives(amount: int, refill_only := false) -> bool:
	var price: int = LIFE_PACKS.get(amount, 0)
	if price <= 0:
		return false
	var cfg := refill()
	var lost := int(cfg.get_value("progress", "lives_lost", 0))
	var balance := int(cfg.get_value("progress", "coins", 0))
	if (refill_only and lost < amount) or balance < price:
		return false
	cfg.set_value("progress", "coins", balance - price)
	add_lives(cfg, amount)
	save_config(cfg)
	return true


static func add_lives(cfg: ConfigFile, amount: int) -> void:
	var lost := int(cfg.get_value("progress", "lives_lost", 0))
	cfg.set_value("progress", "lives_lost", maxi(lost - amount, 0))
	if amount > lost:
		increment(cfg, "extra_lives", amount - lost)


# Через сколько секунд появится следующая жизнь (0 — жизни полные).
static func next_life_in() -> int:
	var cfg := refill()
	if cfg.get_value("progress", "lives_lost", 0) == 0:
		return 0
	return clampi(LIFE_SECONDS - (now() - int(cfg.get_value("progress", "lives_since", 0))), 0, LIFE_SECONDS)


# Начисляет жизни, накопившиеся с прошлого раза (в том числе пока игра была закрыта).
static func refill() -> ConfigFile:
	var cfg := load_config()
	var lost := int(cfg.get_value("progress", "lives_lost", 0))
	if lost == 0:
		return cfg
	var since := int(cfg.get_value("progress", "lives_since", 0))
	var gained := (now() - since) / LIFE_SECONDS
	if gained > 0:
		cfg.set_value("progress", "lives_lost", maxi(lost - gained, 0))
		cfg.set_value("progress", "lives_since", since + gained * LIFE_SECONDS)
		save_config(cfg)
	return cfg


# Время до следующей жизни: «23:59:59». Жизнь копится сутки, минут:секунд не хватает.
static func format_wait(seconds: int) -> String:
	return "%d:%02d:%02d" % [seconds / 3600, seconds / 60 % 60, seconds % 60]


static func now() -> int:
	return int(Time.get_unix_time_from_system())


# Тестовая сессия живёт в памяти и использует обычные правила прогресса.
static func start_test(level: int) -> void:
	if test_config == null:
		var wallpaper := read("menu_wallpaper")
		var speed_mode := read("belt_speed_mode")
		var music := volume(MUSIC_VOLUME)
		var effects := volume(EFFECTS_VOLUME)
		test_config = ConfigFile.new()
		test_config.set_value("progress", "menu_wallpaper", wallpaper)
		test_config.set_value("progress", "belt_speed_mode", speed_mode)
		test_config.set_value("progress", MUSIC_VOLUME, music)
		test_config.set_value("progress", EFFECTS_VOLUME, effects)
	test_config.set_value("progress", "campaign_completed", level - 1)
	test_config.set_value("progress", "lives_lost", 0)
	test_config.set_value("progress", "extra_lives", 0)
	test_config.set_value("progress", "lives_since", 0)


static func stop_test() -> void:
	test_config = null


static func reset() -> void:
	var cfg := load_config()
	cfg.set_value("progress", "campaign_completed", 0)
	for key in cfg.get_section_keys("progress"):
		if key.begins_with("campaign_guide_"):
			cfg.erase_section_key("progress", key)
	save_config(cfg)


static func read(key: String) -> int:
	if key.begins_with("guide_"):
		key = "campaign_" + key
	return load_config().get_value("progress", key, 0)


static func write(key: String, value: int) -> void:
	if key.begins_with("guide_"):
		key = "campaign_" + key
	var cfg := load_config()
	cfg.set_value("progress", key, value)
	save_config(cfg)


static func save_config(cfg: ConfigFile) -> void:
	if test_config == null:
		save_saved_config(cfg)


static func save_saved_config(cfg: ConfigFile) -> void:
	if OS.has_feature("web"):
		var revision := int(cfg.get_value("save", REVISION_KEY, 0))
		cfg.set_value("save", REVISION_KEY, revision + 1)
		save_browser_config(cfg)
	if cfg.save(PATH) != OK:
		push_warning("Не удалось записать progress.cfg")


static func load_config() -> ConfigFile:
	return test_config if test_config != null else load_saved_config()


static func load_saved_config() -> ConfigFile:
	var disk := ConfigFile.new()
	if disk.load(PATH) != OK:
		disk.clear()
	if not OS.has_feature("web"):
		return disk

	# В iframe доступ к localStorage может быть запрещён.
	var saved: Variant = JavaScriptBridge.eval(
		"try { localStorage.getItem(%s) } catch (_) { null }" % JSON.stringify(WEB_KEY)
	)
	var browser := ConfigFile.new()
	if saved is String and browser.parse(saved) != OK:
		browser.clear()
	var cfg := newest_config(disk, browser)
	if cfg.has_section("progress") and (not saved is String or cfg.encode_to_text() != saved):
		save_browser_config(cfg)
	return cfg


static func newest_config(disk: ConfigFile, browser: ConfigFile) -> ConfigFile:
	if not browser.has_section("progress"):
		return disk
	if not disk.has_section("progress"):
		return browser
	var disk_revision := int(disk.get_value("save", REVISION_KEY, 0))
	var browser_revision := int(browser.get_value("save", REVISION_KEY, 0))
	if disk_revision > browser_revision:
		return disk
	if disk_revision == 0 and browser_revision == 0:
		# Старые копии без номера записи: восстанавливаем уровни, сохраняя остальные данные браузера.
		var browser_completed := int(browser.get_value("progress", "campaign_completed", 0))
		var disk_completed := int(disk.get_value("progress", "campaign_completed", 0))
		if disk_completed > browser_completed:
			browser.set_value("progress", "campaign_completed", disk_completed)
			browser.set_value("save", REVISION_KEY, 1)
	return browser


static func save_browser_config(cfg: ConfigFile) -> void:
	# Записываем снимок сразу, пока вкладка открыта и не ждёт синхронизации IndexedDB.
	JavaScriptBridge.eval(
		"try { localStorage.setItem(%s, %s) } catch (_) {}"
		% [JSON.stringify(WEB_KEY), JSON.stringify(cfg.encode_to_text())]
	)
