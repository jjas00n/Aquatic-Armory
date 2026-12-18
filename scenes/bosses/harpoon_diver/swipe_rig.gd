class_name SwipeRig
extends BossAttackRig
## 작살 휘두르기 (Attacks/Swipe) — 옆구리 견제. 판정은 양옆 Hitbox + 애니메이션 트랙.
## 여기선 자세만: 예고 = 작살을 옆으로 젖힘, 공격 구간 = 작살을 한 바퀴 휘두름.

@export var held_harpoon: Node3D
## 예고 때 젖히는 각도 (도)
@export var windup_deg: float = 70.0

var _rest_rot: Vector3


func _ready() -> void:
	if held_harpoon != null:
		_rest_rot = held_harpoon.rotation


func on_update(attack: BossAttack, state: int, t: float, _delta: float) -> void:
	if held_harpoon == null:
		return
	match state:
		Boss.State.TELEGRAPH:
			var k: float = clampf(t / maxf(0.01, attack.telegraph_time * 0.7), 0.0, 1.0)
			held_harpoon.rotation = _rest_rot + Vector3(0.0, deg_to_rad(windup_deg) * k, 0.0)
		Boss.State.ATTACK:
			var k2: float = clampf(t / maxf(0.01, attack.get_active_end()), 0.0, 1.0)
			held_harpoon.rotation = _rest_rot + Vector3(0.0, deg_to_rad(windup_deg) - TAU * k2, 0.0)
		_:
			held_harpoon.rotation = _rest_rot


func on_interrupt() -> void:
	if held_harpoon != null:
		held_harpoon.rotation = _rest_rot
