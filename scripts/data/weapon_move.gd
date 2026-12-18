class_name WeaponMove
extends Resource
## 무기 동작 하나 (베기 1타, 돌진 베기, 회전 후퇴, 찌르기 …). 시간은 동작 시작 = 0 기준 (초).
## WeaponBase가 이 타이밍으로 AnimationPlayer 애니메이션을 자동 생성한다:
##   히트박스 active 트랙, 몸 비틀기/회전(Model rotation:y) 트랙, 궤적(Trail:emitting) 트랙.
## 이동(돌진·후퇴)·무적은 WeaponBase가 코드로 처리한다 (물리 이동이라서).

enum Direction { NONE, FORWARD, BACKWARD }

@export var display_name: String = "Move"
## 동작 전체 길이 (후딜 포함). 끝나면 다음 행동 가능.
@export var duration: float = 0.5

@export_group("Hit")
@export var stamina_cost: float = 12.0
## 무기 씬 기준 Hitbox 경로. 비우면 판정 없음 (순수 회피 동작).
@export var hitbox_path: NodePath
@export var active_start: float = 0.1
@export var active_end: float = 0.2
## 피해 = 생물 공격력 × 이 값 × 속도 보너스
@export var damage_multiplier: float = 1.0
## 속도 보너스: × (1 + 속도/대시속도 × 이 값). 속도 = max(시작 순간 속도, 동작 이동 속도)
@export var speed_bonus: float = 0.0
## 보스 경직치
@export var stagger: float = 15.0
@export var hit_stop: float = 0.06
## 맞혔을 때 카메라 흔들림 세기 (m)
@export var hit_shake: float = 0.12
@export var hit_burst_color: Color = Color(0.85, 0.95, 1.0, 0.9)
@export var hit_burst_amount: int = 18

@export_group("Flow")
## 이 시점부터 다음 동작(콤보) 입력을 받음. 음수 = 받지 않음
@export var chain_start: float = -1.0
## 이 시점부터 회피(Space)로 캔슬 가능. 음수 = 캔슬 불가
@export var dodge_cancel_start: float = -1.0

@export_group("Motion")
@export var direction: Direction = Direction.NONE
@export var move_distance: float = 0.0
@export var move_time: float = 0.0
## 1 = 등속, 2 = 처음 빠르고 끝에 감속 (ease-out)
@export var move_ease: float = 1.0
## 이동이 끝난 순간 남기는 속도 (m/s, 이동 방향)
@export var move_exit_speed: float = 1.0
## 무적 구간 (음수 = 없음)
@export var iframes_start: float = -1.0
@export var iframes_end: float = -1.0
## 시작할 때 카메라 FOV 순간 확대 (도)
@export var fov_kick: float = 0.0
## 이 동작 중엔 맞아도 경직·넉백 없음 (피해는 받음)
@export var super_armor: bool = false
## 시작/끝에 물보라
@export var start_splash: bool = false
@export var end_splash: bool = false

@export_group("Pose")
## 몸 비틀기 (Model yaw, 도. +는 왼쪽): 0 → from(히트 시작) → to(히트 끝) → 0(동작 끝)
@export var swing_from_deg: float = 0.0
@export var swing_to_deg: float = 0.0
## 이동 시간 동안 몸 yaw 스핀 횟수 (1 = 360°). 카메라는 안 돈다.
@export var spin_turns: float = 0.0
## 이동 시간 동안 부리 끝 궤적 (무기 씬의 Trail 노드)
@export var trail: bool = false


func has_hit() -> bool:
	return not hitbox_path.is_empty()


func has_motion() -> bool:
	return direction != Direction.NONE and move_distance > 0.0 and move_time > 0.0


func get_move_speed() -> float:
	return move_distance / move_time if has_motion() else 0.0
