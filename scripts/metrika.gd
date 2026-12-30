class_name Metrika
extends RefCounted

# Связь со страницей появляется лишь при первом входе с согласием.
static var _bridge: Object


static func start() -> void:
	if not OS.has_feature("web") or Progress.test_config != null:
		return
	_bridge = JavaScriptBridge.get_interface("pandaMetrika")
	if _bridge != null:
		_bridge.start()


static func enabled() -> bool:
	# Тест, испытания и повтор обучения могут начаться уже после загрузки меню.
	return _bridge != null and Progress.test_config == null


static func completed(number: int, layout: int, first: bool) -> void:
	if enabled():
		_bridge.levelComplete(number, layout, first)


static func booster(id: String, number: int) -> void:
	if enabled():
		_bridge.boosterUsed(id, number)


static func shop(item: String, source: String, result: String) -> void:
	if enabled():
		_bridge.shopClick(item, source, result)


static func lives(count: int, source: String) -> void:
	if enabled():
		_bridge.boughtLives(count, source)
