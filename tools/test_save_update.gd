extends SceneTree

# Обновление PWA может застать запись на диск до завершения синхронизации.
func _initialize() -> void:
	var old := ConfigFile.new()
	old.set_value("progress", "campaign_completed", 28)
	old.set_value("progress", "coins", 137)
	old.set_value("save", "revision", 6)
	var latest := ConfigFile.new()
	assert(latest.parse(old.encode_to_text()) == OK)
	Progress.test_config = latest
	assert(Progress.complete(28))
	latest.set_value("save", "revision", 7)
	for source in [Progress.newest_config(old, latest), Progress.newest_config(latest, old)]:
		Progress.test_config = source
		assert(Progress.completed() == 29)
		assert(not Progress.complete(28))
		assert(Progress.coins() == 177 and Progress.crystals() == 2)
	print("PASS выбор свежего сохранения и защита награды")
	quit()
