extends SceneTree
## Тесты магазина бесконечного режима: каталог и цены, действие улучшений в симуляции,
## путь в игре «сектор пройден → итоги → магазин → покупка → следующий сектор».
## Запуск:  godot --headless --path . --script res://tools/shop_test.gd

const C := preload("res://scripts/core/game_config.gd")
const K := Bonus.Kind
const DT := 1.0 / 120.0

var _failures := 0
var _count := 0
var _t := 0.0
var _step := 0
var _game: Node
var gs: Node


func _initialize() -> void:
	gs = root.get_node("GameState")
	_test_catalog()
	_test_perks_in_sim()
	_test_second_chance()
	# Путь в игре — по кадрам, см. _process.
	gs.mode = gs.Mode.ENDLESS
	gs.start_level = 0
	gs.return_to_editor = false
	change_scene_to_file("res://scenes/game.tscn")


func _test_catalog() -> void:
	var lv := {}
	_check(Upgrades.price("life", lv) == 2000 and Upgrades.price("life", {"life": 2}) == 3000, "жизнь: 2000, дальше +500 за каждую")
	_check(Upgrades.price("wide", {}) == 2500 and Upgrades.price("wide", {"wide": 2}) == 12000 and Upgrades.price("wide", {"wide": 3}) == -1, "широкая планка: 2500/5000/12000, потом всё")
	_check(not Upgrades.can_buy("wide", {}, 2499, 5) and Upgrades.can_buy("wide", {}, 2500, 5), "не хватает кредитов — нельзя")
	_check(not Upgrades.can_buy("life", {}, 99999, C.MAX_LIVES), "жизнь при 9 жизнях — нельзя")
	var p := Upgrades.perks_for({"wide": 2, "luck": 2, "filter": 1, "brake": 2, "long": 2, "short": 1, "score": 1, "big": 1, "net": 1})
	_check(is_equal_approx(p.paddle_width_mult, 1.3) and is_equal_approx(p.bonus_chance_mult, 2.0) and is_equal_approx(p.negative_share_mult, 0.75)
		and is_equal_approx(p.speed_mult, 0.9) and is_equal_approx(p.positive_duration_mult, 2.0) and is_equal_approx(p.negative_duration_mult, 0.5)
		and is_equal_approx(p.score_mult, 1.25) and p.start_ball_size == 2 and p.start_net, "уровни улучшений → параметры партии")


func _sim(rows := ["............", "111111111111", "111111111111"]) -> Simulation:
	var level := LevelData.from_grid(PackedStringArray(rows))
	level.bonus_chance = 0.1
	return Simulation.new(level, 5)


func _test_perks_in_sim() -> void:
	var sim := _sim()
	var base_speed := sim.current_speed()
	sim.set_perks(Upgrades.perks_for({"wide": 2, "big": 1, "pierce": 1, "net": 1, "brake": 2, "laser": 1}))
	_check(is_equal_approx(sim.paddle_width, C.PADDLE_BASE_WIDTH * 1.3), "широкая планка сразу")
	_check(sim.balls[0].radius == C.BALL_RADIUS_BIG and sim.balls[0].pierce, "большой бронебойный шарик сразу")
	_check(sim.net and sim.is_active(K.LASER) and is_equal_approx(sim.effects[K.LASER], 10.0), "сетка и лазерный старт")
	_check(is_equal_approx(sim.current_speed(), base_speed * 0.9), "тормоз: скорость ×0,9")
	sim.launch()
	sim.balls[0].lost = true
	sim._remove_lost_balls()
	_check(is_equal_approx(sim.paddle_width, C.PADDLE_BASE_WIDTH * 1.3) and sim.balls[0].radius == C.BALL_RADIUS_BIG
		and sim.balls[0].pierce and sim.net, "после потери жизни улучшения на месте")
	_check(not sim.is_active(K.LASER), "лазерный старт — только в начале сектора")

	var s2 := _sim()
	s2.set_perks(Upgrades.perks_for({"long": 2, "short": 1}))
	s2.launch()
	s2.apply_bonus(K.SLOW)
	s2.apply_bonus(K.INVERT)
	_check(is_equal_approx(s2.effects[K.SLOW], 30.0) and is_equal_approx(s2.effects[K.INVERT], 4.0), "долгие бонусы ×2, короткие штрафы ×0,5")

	var gained := [0, 0]
	for i in 2:
		var s3 := _sim()
		s3.set_perks(Upgrades.perks_for({"score": 2} if i == 1 else {}))
		s3.launch()
		for c in 6:
			s3._hit_brick(s3.brick_at(c, 1), SimBall.new())
		gained[i] = s3.score
	_check(absf(float(gained[1]) / gained[0] - 1.5) < 0.05, "множитель очков ×1,5 (%d против %d)" % [gained[1], gained[0]])

	# Удача: на 2000 разрушенных кирпичей капсул вдвое больше (шанс 10 % → 20 %).
	var drops := [0, 0]
	for i in 2:
		var sd := _sim()
		sd.set_perks(Upgrades.perks_for({"luck": 2} if i == 1 else {}))
		sd.launch()
		for k in 2000:
			sd._maybe_drop_capsule(sd.brick_at(k % 12, 1))
			drops[i] += sd.capsules.size()
			sd.capsules.clear()
	_check(drops[1] > drops[0] * 1.7 and drops[1] < drops[0] * 2.3, "удача ×2: капсул %d против %d" % [drops[1], drops[0]])

	var s4 := _sim()
	s4.set_perks(Upgrades.perks_for({"magnet": 1}))
	s4.launch()
	s4._spawn_capsule(K.EXPAND, Vector2(100, 700), true)
	for i in 30:
		s4.step(DT, 500)
	_check(s4.capsules[0].pos.x > 150, "вечный магнит тянет капсулы без бонуса")


func _test_second_chance() -> void:
	var sim := Simulation.new(LevelData.from_grid(PackedStringArray(["111111111111"])), 1, 1)
	sim.set_perks(Upgrades.perks_for({"revive": 1}))
	sim.launch()
	sim.pop_events()
	sim.balls[0].lost = true
	sim._remove_lost_balls()
	var revived := false
	for e in sim.pop_events():
		if e["type"] == Simulation.Ev.SECOND_CHANCE:
			revived = true
	_check(revived and sim.lives == 1 and sim.state == Simulation.State.READY and not sim.perks.second_chance, "второй шанс: воскрешение с одной жизнью")
	sim.launch()
	sim.balls[0].lost = true
	sim._remove_lost_balls()
	_check(sim.state == Simulation.State.GAME_OVER, "второй шанс одноразовый")


func _process(delta: float) -> bool:
	_t += delta
	match _step:
		0:
			if _t > 0.3:
				_game = current_scene
				_game._sim.score = 9000
				_game._sim.launch()
				_game._sim._level_cleared()              # сектор пройден
				_game._on_sim_event({"type": Simulation.Ev.LEVEL_CLEARED, "pos": Vector2.ZERO, "clear_bonus": 0, "lives_bonus": 0})
				_step = 1
				_t = 0.0
		1:
			if _t > 1.5:
				root.get_node("InputRouter").launch_requested.emit()   # клик после итогов
				_step = 2
		2:
			_check(_game._shop != null, "после итогов открылся магазин")
			var credits: int = gs.endless_credits(_game._sim.score)
			var score_before: int = _game._sim.score
			var lives_before: int = _game._sim.lives
			_game._on_shop_purchase("life")
			_game._on_shop_purchase("wide")
			_check(gs.endless_spent == 4500 and gs.endless_credits(_game._sim.score) == credits - 4500, "кредиты списаны (2000 + 2500)")
			_check(_game._sim.lives == lives_before + 1 and gs.endless_upgrades.get("wide", 0) == 1, "куплены жизнь и широкая планка")
			_check(_game._sim.score == score_before, "траты не уменьшают счёт")
			_game._on_shop_purchase("pierce")                   # 20000 — не хватает
			_check(gs.endless_upgrades.get("pierce", 0) == 0 and gs.endless_spent == 4500, "на дорогое не хватило — ничего не списано")
			_game._shop.closed.emit()                            # «В сектор 2»
			_step = 3
		3:
			_check(_game._shop == null and gs.level_index == 1 and _game._sim.state == Simulation.State.READY, "следующий сектор начался")
			_check(is_equal_approx(_game._sim.paddle_width, C.PADDLE_BASE_WIDTH * 1.15), "улучшение действует в новом секторе")
			_check(_game._sim.lives == C.START_LIVES + 1, "купленная жизнь перешла в новый сектор")
			_game._restart_game()
			_step = 4
		4:
			_check(gs.endless_upgrades.is_empty() and gs.endless_spent == 0 and is_equal_approx(_game._sim.paddle_width, C.PADDLE_BASE_WIDTH), "новая партия — без улучшений и трат")
			print("ИТОГ: %s (%d проверок)" % ["OK" if _failures == 0 else "ПРОВАЛОВ: %d" % _failures, _count])
			quit(0 if _failures == 0 else 1)
	return false


func _check(ok: bool, what: String) -> void:
	_count += 1
	if not ok:
		_failures += 1
		print("ПРОВАЛ: ", what)
