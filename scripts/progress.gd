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
	return read("completed")


static func complete(index: int) -> void:
	if index != completed():
		return
	write("completed", index + 1)


# Номер следующей раскладки сохраняется и при перезагрузке страницы.
static func take_layout_variant(index: int, count: int) -> int:
	var cfg := load_config()
	var key := "layout_variant_%d" % index
	var variant := posmod(int(cfg.get_value("progress", key, 0)), count)
	cfg.set_value("progress", key, (variant + 1) % count)
	save_config(cfg)
	return variant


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


# Монеты зачисляются сразу, а главный экран потом показывает, как они «капают» в счётчик.
static func add_coins(amount: int) -> void:
	write("coins", coins() + amount)
	write("coins_to_show", read("coins_to_show") + amount)


# Сколько недавно полученных монет ещё не показано на главном экране (и забывает о них).
static func take_coins_to_show() -> int:
	var amount := read("coins_to_show")
	if amount > 0:
		write("coins_to_show", 0)
	return amount


# Бустеры (id из BoosterBar.KINDS): сколько есть и выдан ли уже первый в подарок.
# У «+1 места» ключи без суффикса — так он сохранялся, когда был единственным.
static func boosters(id: String) -> int:
	return read(booster_key("boosters", id))


static func use_booster(id: String) -> void:
	write(booster_key("boosters", id), maxi(boosters(id) - 1, 0))


# Купить один бустер за монеты. false — монет не хватает.
static func buy_booster(id: String) -> bool:
	if coins() < BOOSTER_PRICE:
		return false
	write("coins", coins() - BOOSTER_PRICE)
	write(booster_key("boosters", id), boosters(id) + 1)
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
	refill()
	return MAX_LIVES - read("lives_lost")


static func lose_life(level_index: int) -> void:
	if level_index < FREE_LEVELS:
		return
	refill()
	var lost := read("lives_lost")
	if lost == 0:
		write("lives_since", now())
	write("lives_lost", mini(lost + 1, MAX_LIVES))


# Купить одну жизнь за монеты. false — жизни и так полные или монет не хватает.
# Таймер следующей жизни не сбрасывается: купленная жизнь не отнимает накопленное время.
static func buy_life() -> bool:
	refill()
	var lost := read("lives_lost")
	if lost == 0 or coins() < LIFE_PRICE:
		return false
	write("coins", coins() - LIFE_PRICE)
	write("lives_lost", lost - 1)
	return true


# Через сколько секунд появится следующая жизнь (0 — жизни полные).
static func next_life_in() -> int:
	refill()
	if read("lives_lost") == 0:
		return 0
	return maxi(LIFE_SECONDS - (now() - read("lives_since")), 0)


# Начисляет жизни, накопившиеся с прошлого раза (в том числе пока игра была закрыта).
static func refill() -> void:
	var lost := read("lives_lost")
	if lost == 0:
		return
	var since := read("lives_since")
	var gained := (now() - since) / LIFE_SECONDS
	if gained <= 0:
		return
	write("lives_lost", maxi(lost - gained, 0))
	write("lives_since", since + gained * LIFE_SECONDS)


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
	test_config.set_value("progress", "completed", level - 1)
	test_config.set_value("progress", "lives_lost", 0)
	test_config.set_value("progress", "lives_since", 0)


static func stop_test() -> void:
	test_config = null


static func reset() -> void:
	write("completed", 0)


static func read(key: String) -> int:
	return load_config().get_value("progress", key, 0)


static func write(key: String, value: int) -> void:
	var cfg := load_config()
	cfg.set_value("progress", key, value)
	save_config(cfg)


enum GraphicsQuality { HIGH, MEDIUM, LOW }
const GRAPHICS_NAMES := ["Высокое", "Среднее", "Низкое"]


enum GraphicsLight { REFLECTIONS, SIMPLE_FIELD, PANDA_HIGHLIGHTS }
const GRAPHICS_LIGHT_NAMES := ["Отражения окружения", "Простой свет поля", "Блики на пандах"]
const DEFAULT_GRAPHICS_LIGHTING := (1 << GraphicsLight.REFLECTIONS) | (1 << GraphicsLight.PANDA_HIGHLIGHTS)


static func graphics_lighting() -> int:
	return int(load_saved_config().get_value("progress", "graphics_lighting", DEFAULT_GRAPHICS_LIGHTING))


static func toggle_graphics_light(option: GraphicsLight) -> int:
	var cfg := load_saved_config()
	var lighting := int(cfg.get_value("progress", "graphics_lighting", DEFAULT_GRAPHICS_LIGHTING)) ^ (1 << option)
	cfg.set_value("progress", "graphics_lighting", lighting)
	save_saved_config(cfg)
	return lighting


static func board_cache_enabled() -> bool:
	return bool(load_saved_config().get_value("progress", "board_cache", false))


static func set_board_cache_enabled(enabled: bool) -> void:
	var cfg := load_saved_config()
	cfg.set_value("progress", "board_cache", enabled)
	save_saved_config(cfg)


static func graphics_quality() -> GraphicsQuality:
	var cfg := load_saved_config()
	return clampi(int(cfg.get_value("progress", "graphics_quality", GraphicsQuality.HIGH)),
		GraphicsQuality.HIGH, GraphicsQuality.LOW) as GraphicsQuality


static func set_graphics_quality(quality: GraphicsQuality) -> void:
	var cfg := load_saved_config()
	cfg.set_value("progress", "graphics_quality", quality)
	save_saved_config(cfg)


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
		var browser_completed := int(browser.get_value("progress", "completed", 0))
		var disk_completed := int(disk.get_value("progress", "completed", 0))
		if disk_completed > browser_completed:
			browser.set_value("progress", "completed", disk_completed)
			browser.set_value("save", REVISION_KEY, 1)
	return browser


static func save_browser_config(cfg: ConfigFile) -> void:
	# Записываем снимок сразу, пока вкладка открыта и не ждёт синхронизации IndexedDB.
	JavaScriptBridge.eval(
		"try { localStorage.setItem(%s, %s) } catch (_) {}"
		% [JSON.stringify(WEB_KEY), JSON.stringify(cfg.encode_to_text())]
	)
