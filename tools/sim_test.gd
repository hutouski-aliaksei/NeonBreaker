extends SceneTree
## Бот-автотест физики и проходимости (без графики).
## Запуск:  godot --headless --path . --script res://tools/sim_test.gd
##
## Бот ведёт планку под ближайший падающий шарик со случайным смещением точки удара,
## играет без бонусов. На каждом шаге проверяются инварианты физики:
##   - шарик не выходит за стены и потолок;
##   - центр шарика не оказывается внутри живого кирпича;
##   - направление единичное, угол не положе минимального.
## Итог по каждому зерну: пройден ли уровень, за сколько, сколько жизней потеряно.

const C := preload("res://scripts/core/game_config.gd")
const TestLevels := preload("res://scripts/sim/test_levels.gd")

const DT := 1.0 / 120.0
const MAX_TIME := 15.0 * 60.0
const SEEDS := 20


func _initialize() -> void:
	var failures := 0
	var level_count := TestLevels.LEVELS.size()
	for li in level_count:
		var level := TestLevels.get_level(li)
		var errors := level.validate()
		if not errors.is_empty():
			print("Уровень %d «%s»: ошибки формата: %s" % [li + 1, level.name, ", ".join(errors)])
			failures += 1
			continue
		print("Уровень %d «%s»" % [li + 1, level.name])
		var times: Array[float] = []
		for s in SEEDS:
			var r := _run(level, s)
			if not r["ok"]:
				failures += 1
			times.append(r["time"])
			print("  seed %2d: %s  время %6.1f c  жизней потеряно %d  ударов о планку %4d  счёт %6d%s" % [
				s, "ПРОЙДЕН " if r["cleared"] else "НЕ ПРОЙДЕН", r["time"], r["lost"], r["hits"], r["score"],
				"" if r["violations"] == 0 else "  НАРУШЕНИЙ: %d (%s)" % [r["violations"], r["first"]]])
		times.sort()
		print("  медиана времени: %.1f c" % times[times.size() / 2])
	print("ИТОГ: %s" % ("OK" if failures == 0 else "ПРОВАЛОВ: %d" % failures))
	quit(0 if failures == 0 else 1)


func _run(level: LevelData, p_seed: int) -> Dictionary:
	var sim := Simulation.new(level, p_seed, 99)
	var bot := Autopilot.new(p_seed)
	var violations := 0
	var first := ""
	var steps := int(MAX_TIME / DT)
	var lives_start := sim.lives

	for i in steps:
		if sim.state == Simulation.State.READY:
			sim.launch()
		sim.step(DT, bot.target_x(sim))
		bot.observe(sim.pop_events())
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
		"lost": lives_start - sim.lives,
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
		for brick in sim.bricks:
			if brick.alive and brick.rect.has_point(ball.pos):
				return "центр шарика внутри кирпича (%d,%d)" % [brick.col, brick.row]
	return ""
