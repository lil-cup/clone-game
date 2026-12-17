class_name Progress

# Прогресс игрока. Уровни проходятся строго по порядку:
# пройденные закрыты, открыт только следующий за ними.

const PATH := "user://progress.cfg"
# Временный доступ к ×2 для проверки мобильной производительности.
const FREE_SPEED_TEST := true
const WEB_KEY := "clone-game.progress"
const REVISION_KEY := "revision"

# Сколько монет даём за пройденный уровень.
const LEVEL_REWARD := 40
const DAILY_REWARDS_FROM := 10
const DAILY_COINS := [40, 40, 40, 40, 60, 60, 120]

# Жизни: проигрыш или выход из уровня стоит одной, без жизней играть нельзя.
const MAX_LIVES := 5
const LIFE_SECONDS := 24 * 60 * 60  # за сколько восстанавливается одна жизнь (сутки)
const FREE_LEVELS := 1         # на обучении (первом уровне) жизни не тратятся
const LIFE_PRICE := 800        # жизнь можно купить за монеты
const BOOSTER_PRICE := 400     # любой бустер тоже
const BOOSTER_GIFT_AMOUNT := 3

static var test_config: ConfigFile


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
	var collected := count % DAILY_COINS.size()
	if count > 0 and not available and collected == 0:
		collected = DAILY_COINS.size()
	return {"today": today, "available": available, "collected": collected}


static func claim_daily() -> int:
	var cfg := load_config()
	var status := daily_status(cfg)
	if not status.available:
		return 0
	var amount: int = DAILY_COINS[status.collected]
	cfg.set_value("progress", "daily_date", status.today)
	cfg.set_value("progress", "daily_count", int(cfg.get_value("progress", "daily_count", 0)) + 1)
	cfg.set_value("progress", "coins", int(cfg.get_value("progress", "coins", 0)) + amount)
	save_config(cfg)
	return amount


static func crystals() -> int:
	return read("crystals")


static func has_speed_boost() -> bool:
	return read("speed_boost") != 0


static func can_use_speed_boost() -> bool:
	return FREE_SPEED_TEST or has_speed_boost()


static func speed_boost_enabled() -> bool:
	if not can_use_speed_boost():
		return false
	var mode := read("belt_speed_mode")
	return mode == 2 or (mode == 0 and has_speed_boost())


static func set_speed_boost_enabled(enabled: bool) -> void:
	write("belt_speed_mode", 2 if enabled else 1)


static func unlock_speed_boost() -> void:
	# Пока покупка тестовая: баланс кристаллов не меняется.
	write("speed_boost", 1)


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


# Купить один бустер за монеты. false — монет не хватает.
static func buy_booster(id: String) -> bool:
	var cfg := load_config()
	var balance := int(cfg.get_value("progress", "coins", 0))
	if balance < BOOSTER_PRICE:
		return false
	var key := booster_key("boosters", id)
	cfg.set_value("progress", "coins", balance - BOOSTER_PRICE)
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


# Храним не сколько жизней есть, а сколько потеряно: у нового игрока по умолчанию 0 потерь = полные жизни.
# lives_since — когда началось восстановление следующей жизни.
static func lives() -> int:
	var cfg := refill()
	return MAX_LIVES - int(cfg.get_value("progress", "lives_lost", 0))


static func lose_life(level_index: int) -> void:
	if level_index < FREE_LEVELS:
		return
	var cfg := refill()
	var lost := int(cfg.get_value("progress", "lives_lost", 0))
	if lost == 0:
		cfg.set_value("progress", "lives_since", now())
	cfg.set_value("progress", "lives_lost", mini(lost + 1, MAX_LIVES))
	save_config(cfg)


# Купить одну жизнь за монеты. false — жизни и так полные или монет не хватает.
# Таймер следующей жизни не сбрасывается: купленная жизнь не отнимает накопленное время.
static func buy_life() -> bool:
	var cfg := refill()
	var lost := int(cfg.get_value("progress", "lives_lost", 0))
	var balance := int(cfg.get_value("progress", "coins", 0))
	if lost <= 0 or balance < LIFE_PRICE:
		return false
	cfg.set_value("progress", "coins", balance - LIFE_PRICE)
	cfg.set_value("progress", "lives_lost", lost - 1)
	save_config(cfg)
	return true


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
		test_config = ConfigFile.new()
		test_config.set_value("progress", "menu_wallpaper", wallpaper)
		test_config.set_value("progress", "belt_speed_mode", speed_mode)
	test_config.set_value("progress", "campaign_completed", level - 1)
	test_config.set_value("progress", "lives_lost", 0)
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
