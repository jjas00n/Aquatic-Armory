class_name Hurtbox
extends Area3D
## 맞는 판정 영역. 플레이어는 레이어 5(player hurtbox), 보스는 레이어 6(boss weakpoint).
## 상대 Hitbox가 감지해서 receive_hit()을 호출한다.
## Creature는 set_layer()로 레이어를 정하고, 보스는 씬에서 layer = 6으로 둔다.

## 피격 (배율 적용 전 원래 피해, 경직치)
signal hit_received(damage: float, source: Node, stagger: float)
## 무적(회피 등)으로 피격을 흘려냈을 때
signal hit_evaded(damage: float, source: Node)

@export var health: HealthComponent
## 충돌 레이어 (5 = player hurtbox, 6 = boss weakpoint)
@export_range(1, 32) var layer: int = 5
## 이 부위에 들어가는 피해 배율 (약점이면 > 1)
@export var damage_multiplier: float = 1.0
## 이 부위에 들어가는 경직치 배율 (산소통 ×2 등)
@export var stagger_multiplier: float = 1.0
## 약점 부위 표시 (데미지 숫자 색 등)
@export var is_weakpoint: bool = false


func _ready() -> void:
	collision_mask = 0
	set_layer(layer)
	monitoring = false
	monitorable = true


func set_layer(value: int) -> void:
	layer = value
	collision_layer = 0
	set_collision_layer_value(value, true)


## damage: 원래 피해(배율 적용 전), stagger: 경직 누적치. 실제로 들어간 체력 피해를 반환.
func receive_hit(damage: float, source: Node = null, stagger: float = 0.0) -> float:
	if health == null or health.is_dead():
		return 0.0
	if health.invincible:
		hit_evaded.emit(damage, source)
		return 0.0
	hit_received.emit(damage, source, stagger)
	return health.take_damage(damage * damage_multiplier, source)


func is_invincible() -> bool:
	return health != null and health.invincible


## 이 허트박스의 주인 생물 (씬 루트가 Creature일 때).
func get_creature() -> Creature:
	return owner as Creature
