class_name Hurtbox
extends Area3D
## 맞는 판정 영역. 플레이어는 레이어 5(player hurtbox), 적은 레이어 6(boss weakpoint).
## 상대 히트박스가 감지해서 receive_hit()을 호출한다. 레이어는 Creature가 set_layer()로 정한다.

signal hit_received(damage: float, source: Node)
## 무적(회피 등)으로 피격을 흘려냈을 때
signal hit_evaded(damage: float, source: Node)

const LAYER_HURTBOX: int = 5

@export var health: HealthComponent


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	set_collision_layer_value(LAYER_HURTBOX, true)
	monitoring = false
	monitorable = true


func set_layer(layer: int) -> void:
	collision_layer = 0
	set_collision_layer_value(layer, true)


func receive_hit(damage: float, source: Node = null) -> void:
	if health == null or health.is_dead():
		return
	if health.invincible:
		hit_evaded.emit(damage, source)
		return
	hit_received.emit(damage, source)
	health.take_damage(damage, source)


func is_invincible() -> bool:
	return health != null and health.invincible


## 이 허트박스의 주인 생물 (씬 루트).
func get_creature() -> Creature:
	return owner as Creature
