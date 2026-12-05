class_name Autopilot
extends RefCounted
## Простой бот: ведёт планку под шарик, который раньше всех долетит до планки,
## и после каждого отскока выбирает случайную точку удара на планке.
## Используется в автотестах (tools/) и в демо-режиме (флаг запуска --autoplay).

const C := preload("res://scripts/core/game_config.gd")

## Доля полуширины планки, в пределах которой бот выбирает точку удара.
var aim_spread := 0.8
var rng := RandomNumberGenerator.new()
var _aim := 0.0


func _init(p_seed := 0) -> void:
	rng.seed = p_seed * 7919 + 1


## Вызывать после sim.pop_events() — бот реагирует на отскоки от планки.
func observe(events: Array[Dictionary]) -> void:
	for e in events:
		if e["type"] == Simulation.Ev.PADDLE:
			_aim = rng.randf_range(-aim_spread, aim_spread)


func target_x(sim: Simulation) -> float:
	var best: SimBall = null
	var best_t := INF
	for ball in sim.balls:
		if ball.stuck:
			continue
		var t := INF
		if ball.dir.y > 0.0:
			t = (C.PADDLE_Y - ball.pos.y) / ball.dir.y
		if best == null or t < best_t:
			best = ball
			best_t = t
	if best == null:
		return sim.paddle_x
	return best.pos.x - _aim * sim.paddle_width * 0.5
