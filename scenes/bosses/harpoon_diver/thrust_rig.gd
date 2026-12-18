class_name ThrustRig
extends BossAttackRig
## 작살 3연찌르기 자세 (Attacks/Thrust). 판정은 Hitbox + 애니메이션 트랙 (BossAttack.active_windows).
## 여기선 들고 있는 작살만 움직임: 예고 = 허리로 당김, 각 타격 구간 = 앞으로 찌르고 회수.

@export var held_harpoon: Node3D
## 예고 때 뒤로 당기는 거리 / 찌를 때 앞으로 내미는 거리 (m, 로컬 -Z가 앞)
@export var pull_back: float = 0.5
@export var jab_reach: float = 1.0

var _rest: Vector3


func _ready() -> void:
	if held_harpoon != null:
		_rest = held_harpoon.position


func on_update(attack: BossAttack, state: int, t: float, _delta: float) -> void:
	if held_harpoon == null:
		return
	var z: float = 0.0
	match state:
		Boss.State.TELEGRAPH:
			z = pull_back * clampf(t / maxf(0.01, attack.telegraph_time * 0.7), 0.0, 1.0)
		Boss.State.ATTACK:
			z = pull_back
			for w: Vector3 in attack.get_windows():
				if t >= w.x - 0.05 and t < w.y + 0.1:
					# 구간 시작 직전부터 빠르게 내밀고, 끝나면 회수
					var k: float = clampf((t - (w.x - 0.05)) / 0.08, 0.0, 1.0)
					z = lerpf(pull_back, -jab_reach, k)
					break
		Boss.State.RECOVERY:
			# 후딜: 작살 끝이 아래로 처짐
			held_harpoon.position = _rest + Vector3(0.0, -0.25, -0.2)
			return
	held_harpoon.position = _rest + Vector3(0.0, 0.0, z)


func on_interrupt() -> void:
	if held_harpoon != null:
		held_harpoon.position = _rest


func on_recovery(_attack: BossAttack) -> void:
	pass
