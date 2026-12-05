extends SceneTree
## Бот-автотест физики и проходимости (без графики).
## Запуск:  godot --headless --path . --script res://tools/sim_test.gd
##
## Бот ведёт планку под ближайший падающий шарик со случайным смещением точки удара,
## по умолчанию играет без бонусов (гарантия проходимости). На каждом шаге проверяются инварианты физики:
##   - шарик не выходит за стены и потолок;
##   - центр шарика не оказывается внутри живого кирпича;
##   - направление единичное, угол не положе минимального.
## Итог по каждому уровню: сколько прогонов пройдено, медиана и максимум времени.
##
## Флаги (после «--»): --level=<путь> — проверить один файл вместо кампании;
##                     --seeds=N — число прогонов на уровень (по умолчанию 10);
##                     --verbose — строка на каждый прогон;
##                     --bonuses — с бонусами и штрафами (проверка устойчивости, бот жмёт «запуск»
##                                 каждый шаг: запускает шарик и отпускает его с липкой планки).

const C := preload("res://scripts/core/game_config.gd")

const DT := 1.0 / 120.0
const MAX_TIME := 15.0 * 60.0


func _initialize() -> void:
	var seeds := 10
	var verbose := false
	var bonuses := false
	var errors: Array[String] = []
	var paths := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--level="):
			paths.append(arg.trim_prefix("--level="))
		elif arg.begins_with("--seeds="):
			seeds = maxi(1, arg.trim_prefix("--seeds=").to_int())
		elif arg == "--verbose":
			verbose = true
		elif arg == "--bonuses":
			bonuses = true
	if paths.is_empty():
		paths = LevelLoader.campaign_paths(errors)

	var failures := errors.size()
	for e in errors:
		print("ОШИБКА: ", e)

	for path in paths:
		var loaded := LevelLoader.load_file(path)
		var level: LevelData = loaded["level"]
		if level == null:
			print("%s: ОШИБКИ ФОРМАТА: %s" % [path.get_file(), "; ".join(PackedStringArray(loaded["errors"]))])
			failures += 1
			continue
		var times: Array[float] = []
		var passed := 0
		var max_lost := 0
		var problems := PackedStringArray()
		for s in seeds:
			var r := _run(level, s, bonuses, paths.find(path) + 1)
			times.append(r["time"])
			max_lost = maxi(max_lost, r["lost"])
			if r["ok"]:
				passed += 1
			else:
				failures += 1
				problems.append("seed %d: %s" % [s, "не пройден" if not r["cleared"] else ""] + \
					("" if r["violations"] == 0 else " нарушений %d, первое: %s" % [r["violations"], r["first"]]))
			if verbose:
				print("    seed %2d: %s  время %6.1f c  жизней потеряно %d  ударов о планку %4d  счёт %6d" % [
					s, "ПРОЙДЕН " if r["cleared"] else "НЕ ПРОЙДЕН", r["time"], r["lost"], r["hits"], r["score"]])
		times.sort()
		print("%-28s «%s»: пройдено %d/%d, время медиана %.0f c, макс %.0f c, макс. потеря жизней %d" % [
			path.get_file(), level.name, passed, seeds, times[times.size() / 2], times[-1], max_lost])
		for p in problems:
			print("    ", p)
	print("ИТОГ: %s" % ("OK" if failures == 0 else "ПРОВАЛОВ: %d" % failures))
	quit(0 if failures == 0 else 1)


func _run(level: LevelData, p_seed: int, bonuses: bool, level_number: int) -> Dictionary:
	var sim := Simulation.new(level, p_seed, 99)
	sim.bonuses_enabled = bonuses
	sim.level_number = level_number
	var bot := Autopilot.new(p_seed)
	var violations := 0
	var first := ""
	var steps := int(MAX_TIME / DT)
	var lost := 0

	for i in steps:
		if sim.state == Simulation.State.READY or bonuses:
			sim.launch()
		sim.step(DT, bot.target_x(sim))
		var events := sim.pop_events()
		bot.observe(events)
		for e in events:
			if e["type"] == Simulation.Ev.LIFE_LOST:
				lost += 1
		if sim.state == Simulation.State.LEVEL_CLEARED or sim.state == Simulation.State.GAME_OVER:
			break
		var v := _check(sim)
		if v != "":
			violations += 1
			if first == "":
				first = "t=%.2f %s" % [sim.time, v]

	var cleared := sim.state == Simulation.State.LEVEL_CLEARED
	return {
		"ok": cleared and violations == 0,
		"cleared": cleared,
		"time": sim.time,
		"lost": lost,
		"hits": sim.paddle_hits,
		"score": sim.score,
		"violations": violations,
		"first": first,
	}


func _check(sim: Simulation) -> String:
	var pr := C.PLAY_RECT
	for ball in sim.balls:
		var r := ball.radius
		if ball.pos.x - r < pr.position.x - 0.01 or ball.pos.x + r > pr.end.x + 0.01:
			return "шарик в стене x=%.2f" % ball.pos.x
		if ball.pos.y - r < pr.position.y - 0.01:
			return "шарик в потолке y=%.2f" % ball.pos.y
		if absf(ball.dir.length() - 1.0) > 0.001:
			return "направление не единичное"
		if not ball.stuck and absf(ball.dir.y) < sin(Simulation.MIN_ANGLE_FROM_HORIZONTAL) - 0.001:
			return "слишком пологий угол"
		if sim.paddle_width < C.PADDLE_MIN_WIDTH - 0.01 or sim.paddle_width > C.PADDLE_MAX_WIDTH + 0.01:
			return "ширина планки вне пределов %.1f" % sim.paddle_width
		if sim.balls.size() > Simulation.MULTI_MAX_BALLS:
			return "шариков больше 12"
		for brick in sim.bricks:
			if brick.alive and brick.rect.has_point(ball.pos):
				return "центр шарика внутри кирпича (%d,%d)" % [brick.col, brick.row]
	return ""
