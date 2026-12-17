@abstract
class_name WeaponBase
extends Node3D
## 모든 무기의 부모. 하위 클래스는 _perform_attack()/_perform_special()만 구현하면 된다.
## 컨트롤러는 try_attack()/try_special()을 호출하고, 쿨다운은 여기서 처리한다.

signal attacked
signal special_used

@export var attack_cooldown: float = 0.5
@export var special_cooldown: float = 3.0
## 기본 공격 피해 배율 (최종 피해 = 생물 공격력 × 배율 × 보너스)
@export var attack_multiplier: float = 1.0
@export var special_multiplier: float = 1.5

var creature: Creature

var _attack_timer: float = 0.0
var _special_timer: float = 0.0


func setup(owner_creature: Creature) -> void:
	creature = owner_creature


func _physics_process(delta: float) -> void:
	_attack_timer = maxf(0.0, _attack_timer - delta)
	_special_timer = maxf(0.0, _special_timer - delta)


func can_attack() -> bool:
	return _attack_timer <= 0.0 and _is_owner_alive()


func can_special() -> bool:
	return _special_timer <= 0.0 and _is_owner_alive()


func try_attack() -> bool:
	if not can_attack():
		return false
	_attack_timer = attack_cooldown
	_perform_attack()
	attacked.emit()
	return true


func try_special() -> bool:
	if not can_special():
		return false
	_special_timer = special_cooldown
	_perform_special()
	special_used.emit()
	return true


## 남은 쿨다운 비율 (0 = 사용 가능, 1 = 방금 사용). HUD용.
func get_attack_cooldown_ratio() -> float:
	return _attack_timer / attack_cooldown if attack_cooldown > 0.0 else 0.0


func get_special_cooldown_ratio() -> float:
	return _special_timer / special_cooldown if special_cooldown > 0.0 else 0.0


func get_damage(multiplier: float) -> float:
	if creature == null:
		return 0.0
	return creature.get_attack_power() * multiplier


func _is_owner_alive() -> bool:
	return creature != null and not creature.is_dead()


@abstract func _perform_attack() -> void
@abstract func _perform_special() -> void
