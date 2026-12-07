extends SceneTree
## Прогон экономики магазина: бот играет сектора бесконечного режима с бонусами и после каждого
## покупает улучшения по простой стратегии (по списку приоритетов, пока хватает кредитов).
## Запуск:  godot --headless --path . --script res://tools/endless_shop_test.gd -- --seed=1 --sectors=20
## Печатает по секторам: заработано, кредиты, покупки; в конце — когда что куплено.

const C := preload("res://scripts/core/game_config.gd")
const DT := 1.0 / 120.0
const MAX_TIME := 15.0 * 60.0
const PRIORITY := ["wide", "luck", "brake", "score", "long", "filter", "magnet", "net", "laser",
	"short", "big", "revive", "pierce"]


func _initialize() -> void:
	var game_seed := 1
	var sectors := 20
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			game_seed = arg.trim_prefix("--seed=").to_int()
		elif arg.begins_with("--sectors="):
			sectors = arg.trim_prefix("--sectors=").to_int()
	var lives := C.START_LIVES
	var score := 0
	var spent := 0
	var levels := {}
	var bought_at := {}
	var prev := 0
	for n in range(1, sectors + 1):
		var level := LevelGenerator.generate(n, game_seed)
		var sim := Simulation.new(level, game_seed * 1000 + n, lives, score)
		sim.level_number = n
		sim.set_perks(Upgrades.perks_for(levels))
		var bot := Autopilot.new(game_seed * 1000 + n)
		for i in int(MAX_TIME / DT):
			sim.launch()
			sim.step(DT, bot.target_x(sim))
			bot.observe(sim.pop_events())
			if sim.state != Simulation.State.PLAYING and sim.state != Simulation.State.READY:
				break
		if sim.state != Simulation.State.LEVEL_CLEARED:
			print("сектор %2d: НЕ ПРОЙДЕН (%s)" % [n, "конец игры" if sim.state == Simulation.State.GAME_OVER else "время вышло"])
			break
		score = sim.score
		lives = sim.lives
		if (n % 5) == 0:
			lives = mini(lives + 1, C.MAX_LIVES)
		var earned := score - prev
		prev = score
		# Магазин: покупаем по приоритетам, пока хватает. Жизнь — если их меньше трёх.
		var bought := []
		var again := true
		while again:
			again = false
			var order := (["life"] if lives < 3 else []) + PRIORITY
			for id in order:
				var credits := score - spent
				if Upgrades.can_buy(id, levels, credits, lives):
					spent += Upgrades.price(id, levels)
					levels[id] = Upgrades.level_of(levels, id) + 1
					if id == "life":
						lives += 1
					bought.append("%s%d" % [id, levels[id]])
					if not bought_at.has(id):
						bought_at[id] = n
					again = true
					break
		print("сектор %2d: заработано %5d, всего %6d, кредиты после покупок %5d, жизней %d, время %4.0f c  %s" % [
			n, earned, score, score - spent, lives, sim.time, " ".join(PackedStringArray(bought))])
	var line := PackedStringArray()
	for id in PRIORITY:
		line.append("%s: %s" % [id, str(bought_at[id]) if bought_at.has(id) else "—"])
	print("впервые куплено (сектор): ", ", ".join(line))
	quit()
