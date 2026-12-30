extends RefCounted

const MENU := preload("res://sounds/panda_detective.mp3")
const LEVEL := preload("res://sounds/briar_fox.ogg")
const MUSIC := &"Music"
const EFFECTS := &"Effects"
static var player: AudioStreamPlayer
static var active_profile: ConfigFile


# Баланс кликов, музыки и отдельных эффектов сохраняется при любом положении ползунка.
static func set_volume(bus: StringName, percent: int) -> void:
	var index := AudioServer.get_bus_index(bus)
	AudioServer.set_bus_volume_linear(index, maxf(0.0001, percent / 100.0))
	AudioServer.set_bus_mute(index, percent == 0)


# Плеер живёт между сценами, поэтому повторная попытка не обрывает трек.
static func play(tree: SceneTree, track: AudioStream) -> AudioStreamPlayer:
	if not is_instance_valid(player) or active_profile != Progress.test_config:
		active_profile = Progress.test_config
		set_volume(MUSIC, Progress.volume(Progress.MUSIC_VOLUME))
		set_volume(EFFECTS, Progress.volume(Progress.EFFECTS_VOLUME))
	if not is_instance_valid(player):
		# Общая громкость музыки и эффектов без накопления при смене сцен.
		AudioServer.set_bus_volume_linear(0, 1.3)
		player = AudioStreamPlayer.new()
		player.name = "Soundtrack"
		player.bus = MUSIC
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		tree.root.add_child(player)
		tree.root.focus_entered.connect(func():
			if is_instance_valid(player) and player.stream:
				player.stream_paused = false
				if not player.playing:
					player.play()
		)
	if player.stream != track:
		player.stream = track
		player.volume_db = -21.0 if track == LEVEL else -18.0
	if not player.playing:
		player.play()
	return player
