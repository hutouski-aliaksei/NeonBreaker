class_name SimCapsule
extends RefCounted
## Падающая капсула бонуса или штрафа.

var kind: Bonus.Kind = Bonus.Kind.EXPAND
## Центр капсулы.
var pos := Vector2.ZERO
var alive := true
