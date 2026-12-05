extends SceneTree
## Модульные тесты бонусов и штрафов (docs/GDD.md, раздел 5).
## Запуск:  godot --headless --path . --script res://tools/bonus_test.gd

const C := preload("res://scripts/core/game_config.gd")
const DT := 1.0 / 120.0
const K := Bonus.Kind

var _failures := 0
var _count := 0


func _initialize() -> void:
	_test_paddle_width()
	_test_ball_size()
	_test_multi_and_cut()
	_test_speed_effects()
	_test_timed_expiry_and_extend()
	_test_life()
	_test_drops()
	_test_capsule_catch_and_miss()
	_test_magnet()
	_test_life_loss_resets()
	_test_net()
	_test_sticky()
	_test_laser()
	_test_drop_bricks()
	_test_warp()
	_test_score2()
	_test_pick()
	_test_disguise()
	print("ИТОГ: %s (%d проверок)" % ["OK" if _failures == 0 else "ПРОВАЛОВ: %d" % _failures, _count])
	quit(0 if _failures == 0 else 1)


## Симуляция в состоянии PLAYING; шарик уведён наверх, чтобы не мешал.
func _playing(rows := ["............", "111111111111"], chance := 0.0) -> Simulation:
	var level := LevelData.from_grid(PackedStringArray(rows))
	level.bonus_chance = chance
	var sim := Simulation.new(level, 3)
	sim.launch()
	_park_ball(sim.balls[0])
	sim.pop_events()
	return sim


func _park_ball(ball: SimBall) -> void:
	ball.pos = Vector2(360, 700)
	ball.dir = Vector2(sin(0.5), -cos(0.5))


func _has_event(events: Array[Dictionary], type: Simulation.Ev) -> bool:
	for e in events:
		if e["type"] == type:
			return true
	return false


func _test_paddle_width() -> void:
	var sim := _playing()
	sim.apply_bonus(K.EXPAND)
	_check(is_equal_approx(sim.paddle_width, C.PADDLE_BASE_WIDTH * 1.3), "удлинение ×1.3")
	for i in 10:
		sim.apply_bonus(K.EXPAND)
	_check(is_equal_approx(sim.paddle_width, C.PADDLE_MAX_WIDTH), "планка не длиннее ×3")
	for i in 20:
		sim.apply_bonus(K.SHRINK)
	_check(is_equal_approx(sim.paddle_width, C.PADDLE_MIN_WIDTH), "планка не короче 1/3")


func _test_ball_size() -> void:
	var sim := _playing()
	var ball := sim.balls[0]
	sim.apply_bonus(K.BIG)
	_check(ball.radius == C.BALL_RADIUS_BIG and ball.damage == 2, "большой шарик: радиус 15, урон 2")
	sim.apply_bonus(K.PIERCE)
	_check(ball.pierce, "бронебойный")
	sim.apply_bonus(K.RESET)
	_check(ball.radius == C.BALL_RADIUS_NORMAL and ball.damage == 1 and not ball.pierce, "сброс: большой бронебойный стал обычным")
	sim.apply_bonus(K.SMALL)
	_check(ball.radius == C.BALL_RADIUS_SMALL, "малый шарик")
	sim.apply_bonus(K.SMALL)
	_check(ball.radius == C.BALL_RADIUS_SMALL, "меньше малого не бывает")
	sim.apply_bonus(K.RESET)
	_check(ball.radius == C.BALL_RADIUS_SMALL, "сброс не трогает малый шарик")
	sim.apply_bonus(K.BIG)
	sim.apply_bonus(K.BIG)
	sim.apply_bonus(K.MULTI)
	var all_big := true
	for b in sim.balls:
		if b.radius != C.BALL_RADIUS_BIG:
			all_big = false
	_check(all_big, "копии мультишара наследуют размер")

	var sim2 := _playing()
	var b2 := sim2.balls[0]
	b2.pos = Vector2(C.PLAY_RECT.end.x - C.BALL_RADIUS_NORMAL, 700)
	sim2.apply_bonus(K.BIG)
	_check(b2.pos.x + b2.radius <= C.PLAY_RECT.end.x + 0.001, "выросший у стены шарик не залезает в стену")


func _test_multi_and_cut() -> void:
	var sim := _playing()
	sim.apply_bonus(K.MULTI)
	_check(sim.balls.size() == 3, "мультишар: 1 → 3")
	sim.apply_bonus(K.MULTI)
	_check(sim.balls.size() == 9, "мультишар: 3 → 9")
	sim.apply_bonus(K.MULTI)
	_check(sim.balls.size() == Simulation.MULTI_MAX_BALLS, "не больше 12 шариков")
	sim.apply_bonus(K.CUT)
	_check(sim.balls.size() == 4, "минус шарики: 12 → 4")
	sim.apply_bonus(K.CUT)
	_check(sim.balls.size() == 2, "минус шарики: 4 → 2")
	sim.apply_bonus(K.CUT)
	sim.apply_bonus(K.CUT)
	_check(sim.balls.size() == 1, "минус шарики: не меньше одного")


func _test_speed_effects() -> void:
	var sim := _playing()
	var base := sim.current_speed()
	sim.apply_bonus(K.SLOW)
	_check(is_equal_approx(sim.current_speed(), base * 0.7), "замедление ×0.7")
	sim.apply_bonus(K.FAST)
	_check(not sim.is_active(K.SLOW) and is_equal_approx(sim.current_speed(), base * 1.3), "ускорение заменило замедление")


func _test_timed_expiry_and_extend() -> void:
	var sim := _playing()
	sim.apply_bonus(K.LASER)
	sim._update_effects(6.0)
	_check(sim.is_active(K.LASER), "через 6 с лазер ещё действует")
	sim.apply_bonus(K.LASER)
	_check(is_equal_approx(sim.effects[K.LASER], Bonus.DURATION[K.LASER]), "повторный подбор продлевает до полной длительности")
	sim.pop_events()
	sim._update_effects(12.5)
	_check(not sim.is_active(K.LASER), "временный эффект заканчивается")
	_check(_has_event(sim.pop_events(), Simulation.Ev.BONUS_END), "событие окончания эффекта")


func _test_life() -> void:
	var sim := _playing()
	sim.apply_bonus(K.LIFE)
	_check(sim.lives == C.START_LIVES + 1, "+1 жизнь")
	for i in 10:
		sim.apply_bonus(K.LIFE)
	_check(sim.lives == C.MAX_LIVES, "жизней не больше 9")


func _test_drops() -> void:
	var sim := _playing(["G...........", "111111111111"])
	sim._hit_brick(sim.brick_at(0, 0), SimBall.new())
	_check(sim.capsules.size() == 1 and Bonus.is_positive(sim.capsules[0].kind), "золотой всегда роняет положительный бонус")

	var sim2 := _playing(["111111111111", "111111111111"], 1.0)
	for c in 8:
		sim2._hit_brick(sim2.brick_at(c, 0), SimBall.new())
	_check(sim2.capsules.size() == Simulation.MAX_CAPSULES, "не больше 4 падающих капсул")

	var sim3 := _playing(["G11111111111", "111111111111"], 1.0)
	sim3.bonuses_enabled = false
	for c in 6:
		sim3._hit_brick(sim3.brick_at(c, 0), SimBall.new())
	_check(sim3.capsules.is_empty(), "без бонусов капсулы не выпадают")


func _test_capsule_catch_and_miss() -> void:
	var sim := _playing()
	var score0 := sim.score
	sim._spawn_capsule(K.EXPAND, Vector2(sim.paddle_x, C.PADDLE_Y - 40), true)
	for i in 40:
		sim.step(DT, sim.paddle_x)
	_check(sim.capsules.is_empty() and sim.paddle_width > C.PADDLE_BASE_WIDTH, "капсула поймана, эффект применён")
	_check(sim.score - score0 == Simulation.SCORE_CAPSULE, "за капсулу +25 очков")

	var sim2 := _playing()
	sim2._spawn_capsule(K.EXPAND, Vector2(60, C.PADDLE_Y - 40), true)
	for i in 120:
		sim2.step(DT, 600)
	_check(sim2.capsules.is_empty() and is_equal_approx(sim2.paddle_width, C.PADDLE_BASE_WIDTH), "непойманная капсула исчезает без эффекта")


func _test_magnet() -> void:
	var sim := _playing()
	sim.apply_bonus(K.MAGNET)
	sim._spawn_capsule(K.EXPAND, Vector2(100, 700), true)
	var x0 := sim.capsules[0].pos.x
	for i in 30:
		sim.step(DT, 500)
	_check(sim.capsules[0].pos.x > x0 + 50, "магнит тянет капсулу к планке")


func _test_life_loss_resets() -> void:
	var sim := _playing()
	sim.apply_bonus(K.EXPAND)
	sim.apply_bonus(K.BIG)
	sim.apply_bonus(K.PIERCE)
	sim.apply_bonus(K.SLOW)
	sim.apply_bonus(K.NET)
	sim._spawn_capsule(K.FAST, Vector2(360, 600), true)
	sim.balls[0].lost = true
	sim._remove_lost_balls()
	_check(sim.state == Simulation.State.READY and sim.lives == C.START_LIVES - 1, "жизнь потеряна")
	_check(is_equal_approx(sim.paddle_width, C.PADDLE_BASE_WIDTH) and sim.effects.is_empty() and sim.capsules.is_empty(), "сброс планки, эффектов и капсул")
	_check(sim.balls[0].radius == C.BALL_RADIUS_NORMAL and not sim.balls[0].pierce, "шарик снова обычный")
	_check(sim.net, "сетка остаётся до срабатывания")


func _test_net() -> void:
	var sim := _playing()
	sim.apply_bonus(K.NET)
	var ball := sim.balls[0]
	ball.pos = Vector2(80, 1200)
	ball.dir = Vector2(sin(0.4), cos(0.4))
	var saved := false
	for i in 60:
		sim.step(DT, 600)
		if _has_event(sim.pop_events(), Simulation.Ev.NET_SAVE):
			saved = true
	_check(saved and not sim.net and sim.lives == C.START_LIVES and ball.dir.y < 0.0, "сетка спасла шарик и исчезла")


func _test_sticky() -> void:
	var sim := _playing()
	sim.apply_bonus(K.STICKY)
	var ball := sim.balls[0]
	ball.pos = Vector2(sim.paddle_x + 20, C.PADDLE_Y - 60)
	ball.dir = Vector2(sin(0.1), cos(0.1))
	for i in 30:
		sim.step(DT, sim.paddle_x)
	_check(ball.stuck, "липкая планка держит шарик")
	sim.launch()
	_check(not ball.stuck and ball.dir.y < 0.0 and ball.dir.x > 0.0, "запуск отпускает шарик вправо-вверх (лежал правее центра)")
	ball.pos = Vector2(sim.paddle_x, C.PADDLE_Y - 60)
	ball.dir = Vector2(sin(0.1), cos(0.1))
	for i in 30:
		sim.step(DT, sim.paddle_x)
	for i in int(Simulation.STICKY_HOLD / DT) + 2:
		sim.step(DT, sim.paddle_x)
	_check(not ball.stuck, "липкая планка отпускает сама через 3 с")


func _test_laser() -> void:
	var sim := _playing(["............", "............", "111111111111", "MMMMMMMMMMMM"])
	# Шарик держим на планке, чтобы он не бил кирпичи вместо лазера.
	var ball := sim.balls[0]
	ball.stuck = true
	ball.stuck_time = -1000.0
	for i in 60:
		sim.step(DT, sim.paddle_x)
	_check(sim.shots.is_empty(), "без лазера выстрелов нет")
	sim.launch()
	ball.stuck = true
	_check(sim.shots.is_empty(), "«запуск» не стреляет")
	_check(is_equal_approx(Bonus.DURATION[K.LASER], 10.0), "лазер действует 10 с")
	sim.apply_bonus(K.LASER)
	sim.pop_events()
	var volleys := 0
	var left := sim.brick_at(floori((sim.paddle_rect().position.x + Simulation.LASER_INSET - C.GRID_ORIGIN.x) / C.BRICK_SIZE.x), 3)
	for i in int(2.0 / DT):
		sim.step(DT, sim.paddle_x)
		for e in sim.pop_events():
			if e["type"] == Simulation.Ev.LASER_FIRE:
				volleys += 1
	_check(volleys == 4, "лазер сам стреляет 2 раза в секунду (%d залпов за 2 с)" % volleys)
	_check(left.alive, "лазер не пробивает металл")
	for br in sim.bricks:
		if br.type == SimBrick.Type.METAL:
			br.alive = false
	sim._remaining = 99
	for i in int(1.0 / DT):
		sim.step(DT, sim.paddle_x)
	var dead := 0
	for c in 12:
		if not sim.brick_at(c, 2).alive:
			dead += 1
	_check(dead >= 1 and dead <= 2, "лазер разбил кирпичи над пушками (%d)" % dead)
	for i in int(8.0 / DT):
		sim.step(DT, sim.paddle_x)
	sim.pop_events()
	for i in int(1.0 / DT):
		sim.step(DT, sim.paddle_x)
	_check(not sim.is_active(K.LASER) and not _has_event(sim.pop_events(), Simulation.Ev.LASER_FIRE), "через 10 с лазер перестаёт стрелять")


func _test_drop_bricks() -> void:
	var sim := _playing(["111111111111", "1...........", "....G......."])
	var b := sim.brick_at(0, 1)
	var y0 := b.rect.position.y
	sim.apply_bonus(K.DROP)
	_check(b.row == 2 and is_equal_approx(b.rect.position.y, y0 + C.BRICK_SIZE.y), "обвал опустил кирпичи на ряд")
	_check(sim.brick_at(0, 2) == b and sim.brick_at(0, 0) == null, "сетка сдвинулась вместе с кирпичами")
	_check(b.base_row == 1, "цвет ряда сохраняется")
	var rows := []
	for r in 20:
		rows.append("1..........." if r == 19 else "............")
	var sim2 := Simulation.new(LevelData.from_grid(PackedStringArray(rows)), 1)
	sim2.launch()
	for i in 30:
		sim2.apply_bonus(K.DROP)
	var lowest := 0.0
	for br in sim2.bricks:
		lowest = maxf(lowest, br.rect.end.y)
	_check(lowest <= Simulation.DROP_SAFE_Y, "обвал не ниже безопасной линии")


func _test_warp() -> void:
	var sim := _playing()
	sim.apply_bonus(K.WARP)
	for i in 10:
		sim.step(DT, 2000)
	_check(sim.state == Simulation.State.LEVEL_CLEARED, "варп: планка у правой стены — уровень пройден")
	var sim2 := _playing()
	for i in 10:
		sim2.step(DT, 2000)
	_check(sim2.state == Simulation.State.PLAYING, "без варпа стена — просто стена")


func _test_score2() -> void:
	var sim := _playing()
	var s0 := sim.score
	sim._hit_brick(sim.brick_at(0, 1), SimBall.new())
	var normal := sim.score - s0
	sim.apply_bonus(K.SCORE2)
	sim.combo = 0
	s0 = sim.score
	sim._hit_brick(sim.brick_at(1, 1), SimBall.new())
	_check(sim.score - s0 == normal * 2, "очки ×2")


func _test_pick() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var warp_early := 0
	var warp_late := 0
	var wrong_group := 0
	for i in 4000:
		var k := Bonus.pick(rng, true, 1)
		if k == K.WARP:
			warp_early += 1
		if not Bonus.is_positive(k):
			wrong_group += 1
		if Bonus.pick(rng, true, 6) == K.WARP:
			warp_late += 1
		if Bonus.is_positive(Bonus.pick(rng, false, 6)):
			wrong_group += 1
	_check(warp_early == 0, "варп не выпадает до 5-го уровня")
	_check(warp_late > 0, "варп выпадает с 5-го уровня")
	_check(wrong_group == 0, "выбор не путает группы")


func _test_disguise() -> void:
	_check(not Bonus.is_positive(K.DISGUISE), "маскировка — штраф")
	var sim := _playing()
	sim.apply_bonus(K.DISGUISE)
	_check(sim.is_active(K.DISGUISE) and is_equal_approx(sim.effects[K.DISGUISE], 30.0), "маскировка действует 30 с")
	sim._update_effects(29.0)
	_check(sim.is_active(K.DISGUISE), "через 29 с ещё действует")
	sim._update_effects(1.5)
	_check(not sim.is_active(K.DISGUISE), "через 30 с закончилась")
	sim.apply_bonus(K.DISGUISE)
	sim.balls[0].lost = true
	sim._remove_lost_balls()
	_check(not sim.is_active(K.DISGUISE), "потеря жизни снимает маскировку")


func _check(ok: bool, what: String) -> void:
	_count += 1
	if not ok:
		_failures += 1
		print("ПРОВАЛ: ", what)
