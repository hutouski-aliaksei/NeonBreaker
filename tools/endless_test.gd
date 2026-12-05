extends SceneTree
## Бот-автотест проходимости уровней бесконечного режима (без бонусов).
## Запуск:  godot --headless --path . --script res://tools/endless_test.gd -- --from=1 --to=40 --seeds=3
## По каждому уровню: пройден ли на всех зёрнах, медиана и максимум времени.

const DT := 1.0 / 120.0
const MAX_TIME := 15.0 * 60.0


func _initialize() -> void:
	var from := 1
	var to := 40
	var seeds := 3
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--from="):
			from = arg.trim_prefix("--from=").to_int()
		elif arg.begins_with("--to="):
			to = arg.trim_prefix("--to=").to_int()
		elif arg.begins_with("--seeds="):
			seeds = arg.trim_prefix("--seeds=").to_int()
	var failures := 0
	for n in range(from, to + 1):
		var times: Array[float] = []
		var passed := 0
		for s in seeds:
			var level := LevelGenerator.generate(n, 1000 + s)
			var sim := Simulation.new(level, s + 1, 99)
			sim.bonuses_enabled = false
			var bot := Autopilot.new(s + 1)
			for i in int(MAX_TIME / DT):
				if sim.state == Simulation.State.READY:
					sim.launch()
				sim.step(DT, bot.target_x(sim))
				bot.observe(sim.pop_events())
				if sim.state == Simulation.State.LEVEL_CLEARED:
					break
			times.append(sim.time)
			if sim.state == Simulation.State.LEVEL_CLEARED:
				passed += 1
			else:
				failures += 1
		times.sort()
		print("уровень %3d: пройдено %d/%d, время медиана %4.0f c, макс %4.0f c" % [n, passed, seeds, times[times.size() / 2], times[-1]])
	print("ИТОГ: %s" % ("OK" if failures == 0 else "ПРОВАЛОВ: %d" % failures))
	quit(0 if failures == 0 else 1)
