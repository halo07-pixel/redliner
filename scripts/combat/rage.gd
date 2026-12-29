class_name Rage
extends Node
## Thanh Nộ của đại kiếm (0..100): tích khi đánh trúng hoặc đỡ/parry kiếm, tụt chậm khi ngoài giao tranh.

signal changed(current: float, maximum: float)

const MAX_RAGE := 100.0
const OUT_OF_COMBAT_DELAY := 6.0
const DECAY_PER_SEC := 5.0

@export var max_rage: float = MAX_RAGE

var current: float = 0.0
var _idle_time: float = 0.0


func _ready() -> void:
	changed.emit(current, max_rage)


func _physics_process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	if current <= 0.0:
		return
	_idle_time += delta
	if _idle_time < OUT_OF_COMBAT_DELAY:
		return
	current = maxf(current - DECAY_PER_SEC * delta, 0.0)
	changed.emit(current, max_rage)


func add(amount: float) -> void:
	if amount <= 0.0:
		return
	current = minf(current + amount, max_rage)
	_idle_time = 0.0
	changed.emit(current, max_rage)


func try_use(cost: float) -> bool:
	if cost < 0.0 or current < cost:
		return false
	current -= cost
	_idle_time = 0.0
	changed.emit(current, max_rage)
	return true


func drain(amount: float) -> void:
	if amount <= 0.0 or current <= 0.0:
		return
	current = maxf(current - amount, 0.0)
	_idle_time = 0.0
	changed.emit(current, max_rage)


func reset() -> void:
	current = 0.0
	_idle_time = 0.0
	changed.emit(current, max_rage)
