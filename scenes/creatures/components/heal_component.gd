class_name HealComponent
extends Node
## 회복 (먹이 주머니). 횟수제 — 아레나 재시작 때 reset().
##   try_start(): 횟수 1 소모 → cast_time 동안 시전 (이동 느려짐, 공격·회피·대시 불가 = 무방비)
##   시전 완료 → 최대 체력 × ratio 회복. 시전 중 맞으면 끊김 (횟수는 이미 소모됨).
## 수치는 CreatureData의 Heal 그룹. Creature의 자식, setup()으로 연결.

signal cast_started
signal cast_finished(amount: float)
signal cast_interrupted
signal charges_changed(remaining: int, maximum: int)

const GLOW_COLOR: Color = Color(0.35, 1.0, 0.5)

var max_charges: int = 3
var charges: int = 3

var _creature: Creature
var _casting: bool = false
var _cast_time: float = 0.0
var _bubble_timer: float = 0.0


func setup(creature: Creature) -> void:
	_creature = creature
	max_charges = creature.data.heal_charges
	reset()
	creature.health.damaged.connect(func(_a: float, _s: Node) -> void: interrupt())
	creature.died.connect(func(_c: Creature) -> void: interrupt())


## 횟수 채우고 시전 중단 (아레나 재시작)
func reset() -> void:
	_stop_cast()
	charges = max_charges
	charges_changed.emit(charges, max_charges)


func can_start() -> bool:
	if _creature == null or _casting or charges <= 0 or _creature.is_dead():
		return false
	if _creature.health.current_health >= _creature.health.max_health:
		return false  # 꽉 찼으면 낭비 방지
	if _creature.motor.is_dodging() or _creature.motor.is_stunned():
		return false
	return _creature.weapon == null or not _creature.weapon.is_busy()


func try_start() -> bool:
	if not can_start():
		return false
	charges -= 1
	charges_changed.emit(charges, max_charges)
	_casting = true
	_cast_time = 0.0
	_bubble_timer = 0.0
	_creature.motor.stop_dash()
	_creature.motor.speed_multiplier = _creature.data.heal_move_multiplier
	cast_started.emit()
	return true


func is_casting() -> bool:
	return _casting


## 시전 진행도 0~1 (HUD·연출용)
func get_progress() -> float:
	return clampf(_cast_time / maxf(0.01, _creature.data.heal_cast_time), 0.0, 1.0) if _casting else 0.0


## 맞음·사망 등으로 끊김
func interrupt() -> void:
	if not _casting:
		return
	_stop_cast()
	cast_interrupted.emit()


func _physics_process(delta: float) -> void:
	if not _casting:
		return
	_cast_time += delta
	_bubble_timer -= delta
	if _bubble_timer <= 0.0:
		_bubble_timer = 0.2
		HitBurst.spawn(_fx_parent(), _creature.global_position, Color(GLOW_COLOR, 0.7), 6, 1.5, 0.08)
	if _cast_time >= _creature.data.heal_cast_time:
		_stop_cast()
		var before: float = _creature.health.current_health
		_creature.health.heal(_creature.health.max_health * _creature.data.heal_ratio)
		HitBurst.spawn(_fx_parent(), _creature.global_position, Color(GLOW_COLOR, 0.9), 30, 4.0)
		cast_finished.emit(_creature.health.current_health - before)


func _stop_cast() -> void:
	_casting = false
	_cast_time = 0.0
	if _creature != null:
		_creature.motor.speed_multiplier = 1.0


func _fx_parent() -> Node:
	var scene: Node = get_tree().current_scene
	return scene if scene != null else get_tree().root
