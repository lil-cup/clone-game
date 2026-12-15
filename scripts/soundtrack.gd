extends RefCounted

const MENU := preload("res://sounds/panda_detective.mp3")
const LEVEL := preload("res://sounds/briar_fox.ogg")
static var player: AudioStreamPlayer


# Плеер живёт между сценами, поэтому повторная попытка не обрывает трек.
static func play(tree: SceneTree, track: AudioStream) -> AudioStreamPlayer:
	if not is_instance_valid(player):
		player = AudioStreamPlayer.new()
		player.name = "Soundtrack"
		player.process_mode = Node.PROCESS_MODE_ALWAYS
		player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		tree.root.add_child(player)
	if player.stream != track:
		player.stream = track
		player.volume_db = -21.0 if track == LEVEL else -18.0
	if not player.playing:
		player.play()
	return player
