class_name Hurtbox
extends Area3D
## 맞는 판정 영역 (레이어 5). 무기 히트박스(레이어 4, 마스크 5)가 감지해서 receive_hit()을 호출한다.

signal hit_received(damage: float, source: Node)

const LAYER_HURTBOX: int = 5

@export var health: HealthComponent


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	set_collision_layer_value(LAYER_HURTBOX, true)
	monitoring = false
	monitorable = true


func receive_hit(damage: float, source: Node = null) -> void:
	if health == null or health.is_dead():
		return
	hit_received.emit(damage, source)
	health.take_damage(damage, source)


## 이 허트박스의 주인 생물 (씬 루트).
func get_creature() -> Creature:
	return owner as Creature
