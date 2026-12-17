extends SceneTree

# Запуск с --fixed-fps 60. Номер варианта начинается с единицы в отчёте.
const Sim = preload("res://tools/queue_simulation.gd")
const FPS := 60
const PICK := "pick"
var sim := Sim.new()
var used := false
var launches := 0
var edge := {}

func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var start := 1 if args.is_empty() else int(args[0])
	var end := Level.count() if args.size() < 2 else int(args[1])
	var campaign := preload("res://scripts/campaign.gd")
	# Аргументы solo timers запускают только испытания на время без помощи.
	for n in range(start, end + 1):
		if args.has("timers") and not campaign.SECONDS.has(n):
			continue
		for variant in campaign.describe(n).variants:
			await attempt(n, variant, false)
			if n >= campaign.LESSONS.find_key(PICK) and not args.has("solo"):
				await attempt(n, variant, true)
	if root.has_node("Soundtrack"):
		root.get_node("Soundtrack").stop()
	unload_current_scene()
	for i in 12:
		OS.delay_msec(15)
		await process_frame
	quit()


func attempt(n: int, variant: int, allow_pick: bool) -> void:
	Progress.test_config = ConfigFile.new()
	Progress.write("guide_skip", 1)
	Progress.write("campaign_layout_%d" % (n - 1), variant)
	for kind in BoosterBar.KINDS:
		Progress.take_booster_gift(kind.id)
	Game.level_index = n - 1
	change_scene_to_file("res://scenes/game.tscn")
	await scene_changed
	var game := current_scene as Game
	assert(not paused and not game.speed_boost_active)
	used = false
	launches = 0
	var peak := 0
	var frame := 0
	while not game.finished and not game.board_cleared and frame < 300 * FPS:
		assert(is_equal_approx(game.get_process_delta_time(), 1.0 / FPS), "Укажи --fixed-fps 60")
		var occupied := game.slots.size() - game.slots.count(null)
		peak = maxi(peak, occupied)
		if frame % 30 == 0:
			choose(game, occupied, allow_pick)
		await process_frame
		frame += 1
	var outcome := "clear" if game.board_cleared else ("loss" if game.finished else "limit")
	if game.finished:
		await process_frame
		await process_frame
	print("scene,", n, ",", variant+1, ",", int(allow_pick), ",", int(used), ",", outcome, ",", frame, ",", launches, ",", peak, ",", game.level.blocks_left())


func choose(game: Game, occupied: int, allow_pick: bool, full_belt := false) -> void:
	var options := game.slots.filter(func(s): return s != null)
	for col in game.columns:
		if not col.is_empty():
			options.append(col[0])
	var best := -INF
	edge = sim.visible_counts(game.level)
	var selected: Shooter
	var riding := game.on_belt_count()
	# Четвёрки и пятёрки могут выйти целиком на пустую ленту.
	# В конце панды остаются на ленте. Оставшиеся в запасе должны иметь доступ к ней.
	var capacity := game.belt_limit if full_belt or game.endgame() else mini(3, game.belt_limit)
	for s: Shooter in options:
		var team: Array[Shooter] = [s]
		team.append_array(s.linked)
		var limit := mini(game.belt_limit, maxi(capacity, team.size()))
		if riding + team.size() > limit or not team.all(func(m): return game.can_go(m, team)):
			continue
		var score := rate(game, team, occupied)
		if score > best:
			best = score
			selected = s
	if allow_pick and not used and occupied >= 3 and riding < capacity:
		var pick := find_pick(game, occupied, best)
		if pick:
			game.booster_bar.use(PICK)
			assert(game.picking)
			game.pick_any(pick)
			used = true
			launches += 1
			return
	if selected:
		game.send_to_belt(selected)
		launches += 1


# Одна попытка выбрать видимую одиночную панду из второго ряда.
func find_pick(game: Game, occupied: int, best: float) -> Shooter:
	var selected: Shooter
	for col in game.columns:
		if col.size() < 2:
			continue
		var s: Shooter = col[1]
		if s.visible and not s.hidden and s.linked.is_empty() and s.lock_id.is_empty():
			var score := rate(game, [s], occupied, true)
			if score > best and score > 0:
				selected = s
				best = score
	return selected


func rate(game: Game, team: Array[Shooter], occupied: int, picking := false) -> float:
	var first := team.front() as Shooter
	if (first.slot >= 0 or game.on_belt_count() > 0) and sim.visible_hits(team, edge) == 0:
		return -INF
	var opens := 0
	if not picking and first.slot < 0:
		for member in team:
			var col: Array = game.columns[member.column]
			if col.size() > 1:
				var next: Shooter = col[1]
				if next.visible and not next.hidden and next.linked.is_empty():
					opens += int(edge.has(next.color))
	return sim.rate_visible(team, edge, first.slot >= 0, occupied, opens)
