class_name BossAttackRig
extends Node3D
## 보스 패턴 리그(Attacks/<rig_name>)의 선택적 베이스. 코드가 필요한 패턴(투사체·자세 연출)만 상속한다.
## 일반 패턴은 그냥 Node3D + Hitbox + Preview로 충분 (히트박스 on/off는 여전히 AnimationPlayer 트랙).
## Boss가 상태가 바뀔 때 아래 훅을 부른다. state_time = 그 상태에 들어간 뒤 경과 (초).

var boss: Boss


func setup(owner_boss: Boss) -> void:
	boss = owner_boss


## 예고 시작
func on_telegraph(_attack: BossAttack) -> void:
	pass


## 예고 끝 → 공격 시작
func on_active(_attack: BossAttack) -> void:
	pass


## 공격 끝 → 후딜 시작
func on_recovery(_attack: BossAttack) -> void:
	pass


## 이 리그의 패턴이 진행 중일 때 매 물리 프레임 (state: Boss.State, t: 그 상태 경과)
func on_update(_attack: BossAttack, _state: int, _t: float, _delta: float) -> void:
	pass


## 그로기·사망 등으로 끊김 (진행 중이 아니어도 불릴 수 있음)
func on_interrupt() -> void:
	pass


## 아레나 재시작
func on_reset() -> void:
	on_interrupt()
