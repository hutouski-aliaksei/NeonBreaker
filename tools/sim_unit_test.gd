extends SceneTree
## Модульные тесты правил кирпичей в Simulation (без физики полёта шарика).
## Запуск:  godot --headless --path . --script res://tools/sim_unit_test.gd

var _failures := 0
var _count := 0


func _initialize() -> void:
	_test_explosion_hits_neighbors()
	_test_chain_reaction()
	_test_invisible_two_hits()
	_test_explosion_reveals_invisible()
	_test_strong_with_big_ball()
	_test_metal_pierce()
	_test_win_ignores_metal()
	_test_discharge_full_count_in_radius()
	_test_discharge_few_targets()
	_test_discharge_chain()
	_test_discharge_deterministic()
	print("ИТОГ: %s (%d проверок)" % ["OK" if _failures == 0 else "ПРОВАЛОВ: %d" % _failures, _count])
	quit(0 if _failures == 0 else 1)


func _sim(rows: Array) -> Simulation:
	return Simulation.new(LevelData.from_grid(PackedStringArray(rows)), 1)


func _ball(damage := 1, pierce := false) -> SimBall:
	var b := SimBall.new()
	b.damage = damage
	b.pierce = pierce
	return b


func _count_events(sim: Simulation, type: Simulation.Ev) -> int:
	var n := 0
	for e in sim.pop_events():
		if e["type"] == type:
			n += 1
	return n


func _test_explosion_hits_neighbors() -> void:
	var sim := _sim([
		"1111........",
		"1X2M........",
		"1111........",
	])
	sim._hit_brick(sim.brick_at(1, 1), _ball())
	var x := sim.brick_at(1, 1)
	_check(not x.alive, "взрывной разрушен одним ударом")
	var all_normal_dead := true
	for p in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)]:
		if sim.brick_at(p.x, p.y).alive:
			all_normal_dead = false
	_check(all_normal_dead, "взрыв разрушил обычных соседей (8 клеток)")
	var strong := sim.brick_at(2, 1)
	_check(strong.alive and strong.hp == 1, "крепкий-2 получил от взрыва 1 урон")
	_check(sim.brick_at(3, 0).alive and sim.brick_at(3, 2).alive, "кирпичи вне радиуса не задеты")
	_check(sim.brick_at(3, 1).alive, "металл (не сосед) цел")


func _test_chain_reaction() -> void:
	var sim := _sim([
		"XX.X1.......",
		"............",
	])
	sim._hit_brick(sim.brick_at(0, 0), _ball())
	_check(not sim.brick_at(1, 0).alive, "соседний взрывной сдетонировал")
	_check(sim.brick_at(3, 0).alive, "взрывной через пустую клетку не задет")
	_check(_count_events(sim, Simulation.Ev.EXPLOSION) == 2, "ровно два события взрыва")

	var sim2 := _sim(["XXXX1......."])
	sim2._hit_brick(sim2.brick_at(0, 0), _ball())
	_check(not sim2.brick_at(4, 0).alive, "цепь из 4 взрывных дошла до обычного кирпича")


func _test_invisible_two_hits() -> void:
	var sim := _sim(["I1.........."])
	var inv := sim.brick_at(0, 0)
	_check(not inv.revealed, "невидимый скрыт в начале")
	sim._hit_brick(inv, _ball())
	_check(inv.alive and inv.revealed, "первый удар проявил, но не разрушил")
	_check(_count_events(sim, Simulation.Ev.BRICK_REVEALED) == 1, "событие проявления")
	sim._hit_brick(inv, _ball())
	_check(not inv.alive, "второй удар разрушил")


func _test_explosion_reveals_invisible() -> void:
	var sim := _sim(["XI1........."])
	sim._hit_brick(sim.brick_at(0, 0), _ball())
	var inv := sim.brick_at(1, 0)
	_check(inv.alive and inv.revealed, "взрыв рядом проявил невидимый")


func _test_strong_with_big_ball() -> void:
	var sim := _sim(["4..........1"])
	var b := sim.brick_at(0, 0)
	sim._hit_brick(b, _ball(2))
	_check(b.hp == 2, "большой шарик снимает 2 прочности")
	sim._hit_brick(b, _ball(2))
	_check(not b.alive, "крепкий-4 разбит большим шариком за 2 удара")


func _test_metal_pierce() -> void:
	var sim := _sim(["M1.........."])
	var m := sim.brick_at(0, 0)
	sim._hit_brick(m, _ball())
	_check(m.alive, "обычный шарик металл не ломает")
	sim._hit_brick(m, _ball(1, true))
	_check(not m.alive, "бронебойный ломает металл")


func _test_win_ignores_metal() -> void:
	var sim := _sim(["MXM........."])
	sim.launch()
	sim._hit_brick(sim.brick_at(1, 0), _ball())
	_check(sim.state == Simulation.State.LEVEL_CLEARED, "уровень пройден, хотя металл остался")


func _full_grid_with_electric() -> Array:
	var rows := []
	for r in 9:
		rows.append("111111111111")
	rows[4] = "111111E11111"
	rows[3] = "111111M11111"
	return rows


func _test_discharge_full_count_in_radius() -> void:
	var sim := _sim(_full_grid_with_electric())
	var e := sim.brick_at(6, 4)
	sim._hit_brick(e, _ball())
	var dead := 0
	var outside := 0
	for b in sim.bricks:
		if b == e or b.alive:
			continue
		dead += 1
		if Vector2(b.col - 6, b.row - 4).length() > Simulation.DISCHARGE_RADIUS:
			outside += 1
	_check(not e.alive, "электрический разрушен одним ударом")
	_check(dead == Simulation.DISCHARGE_TARGETS, "разряд уничтожил ровно %d кирпичей (уничтожено %d)" % [Simulation.DISCHARGE_TARGETS, dead])
	_check(outside == 0, "все цели разряда в радиусе 4 клеток")
	_check(sim.brick_at(6, 3).alive, "металл рядом с разрядом цел")
	var discharges := 0
	var targets := 0
	for ev in sim.pop_events():
		if ev["type"] == Simulation.Ev.DISCHARGE:
			discharges += 1
			targets = ev["targets"].size()
	_check(discharges == 1 and targets == Simulation.DISCHARGE_TARGETS, "событие разряда со всеми целями")


func _test_discharge_few_targets() -> void:
	var sim := _sim(["E4.2......1.", "M..........."])
	sim._hit_brick(sim.brick_at(0, 0), _ball())
	_check(not sim.brick_at(1, 0).alive, "разряд уничтожил крепкий-4 целиком")
	_check(not sim.brick_at(3, 0).alive, "разряд уничтожил крепкий-2 в радиусе")
	_check(sim.brick_at(10, 0).alive, "кирпич дальше 4 клеток не задет")
	_check(sim.brick_at(0, 1).alive, "металл не задет")


func _test_discharge_chain() -> void:
	var sim := _sim(["E...X1....11"])
	sim._hit_brick(sim.brick_at(0, 0), _ball())
	_check(not sim.brick_at(4, 0).alive, "разряд задел взрывной в 4 клетках")
	_check(not sim.brick_at(5, 0).alive, "взрывной сдетонировал и разрушил соседа вне радиуса разряда")
	_check(sim.brick_at(10, 0).alive, "дальние кирпичи целы")


func _test_discharge_deterministic() -> void:
	var a := _sim(_full_grid_with_electric())
	var b := _sim(_full_grid_with_electric())
	a._hit_brick(a.brick_at(6, 4), _ball())
	b._hit_brick(b.brick_at(6, 4), _ball())
	var same := true
	for i in a.bricks.size():
		if a.bricks[i].alive != b.bricks[i].alive:
			same = false
	_check(same, "одинаковый seed — одинаковые цели разряда")


func _check(ok: bool, what: String) -> void:
	_count += 1
	if not ok:
		_failures += 1
		print("ПРОВАЛ: ", what)
