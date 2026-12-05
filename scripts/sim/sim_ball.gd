class_name SimBall
extends RefCounted
## Шарик в симуляции. Скорость общая для всех шариков и хранится в Simulation,
## здесь — только позиция и единичное направление.

var pos := Vector2.ZERO
var dir := Vector2.UP
var radius := 9.0
## Урон по кирпичу за удар (большой шарик — 2).
var damage := 1
## Бронебойный: разбивает металл.
var pierce := false
## Лежит на планке и ждёт запуска.
var stuck := true
## Смещение по X относительно центра планки, пока шарик лежит на ней.
var stuck_offset := 0.0
## Сколько секунд шарик держится на липкой планке (во время игры).
var stuck_time := 0.0
var lost := false
