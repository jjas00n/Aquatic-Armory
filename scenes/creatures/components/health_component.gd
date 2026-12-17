class_name HealthComponent
extends Node
## 체력 관리. 피해/회복/사망을 시그널로 알린다.

signal health_changed(current: float, maximum: float)
signal damaged(amount: float, source: Node)
signal healed(amount: float)
signal died

## true면 모든 피해 무시 (회피 무적 프레임 등)
@export var invincible: bool = false
## 받는 피해 배율 (보스 그로기 중 추가 피해 등)
var damage_multiplier: float = 1.0

var max_health: float = 100.0
var current_health: float = 100.0


func setup(max_hp: float) -> void:
	max_health = maxf(1.0, max_hp)
	current_health = max_health
	health_changed.emit(current_health, max_health)


## 최대 체력 변경. keep_ratio면 현재 체력 비율 유지 (레벨업 시).
func set_max_health(value: float, keep_ratio: bool = true) -> void:
	var ratio: float = current_health / max_health
	max_health = maxf(1.0, value)
	if keep_ratio:
		current_health = max_health * ratio
	else:
		current_health = minf(current_health, max_health)
	health_changed.emit(current_health, max_health)


## 실제로 들어간 피해량을 반환.
func take_damage(amount: float, source: Node = null) -> float:
	if invincible or is_dead() or amount <= 0.0:
		return 0.0
	var applied: float = minf(amount * damage_multiplier, current_health)
	current_health -= applied
	damaged.emit(applied, source)
	health_changed.emit(current_health, max_health)
	if current_health <= 0.0:
		died.emit()
	return applied


func heal(amount: float) -> void:
	if is_dead() or amount <= 0.0:
		return
	var applied: float = minf(amount, max_health - current_health)
	if applied <= 0.0:
		return
	current_health += applied
	healed.emit(applied)
	health_changed.emit(current_health, max_health)


func is_dead() -> bool:
	return current_health <= 0.0


func get_ratio() -> float:
	return current_health / max_health
