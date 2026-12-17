class_name BossAttack
extends Resource
## 보스 패턴 하나의 데이터. 타임라인 (초, 공격 시작 = 0):
##   [0, telegraph_time)                          예고: 몸 발광 + 범위 미리보기, 대상 추적
##   telegraph_time + [active_start, active_end)  히트박스 ON (AnimationPlayer 트랙)
##   ~ + recovery_time                            후딜(반격 틈)
## 보스 씬의 Attacks/<rig_name> 노드 아래 Hitbox·Preview를 쓴다.

@export var display_name: String = "Attack"
## 보스 씬 Attacks 아래 이 이름의 노드 (Hitbox, Preview 자식)
@export var rig_name: StringName = &""
## 손으로 만든 애니메이션 이름. 비우면 Boss가 위 타이밍으로 자동 생성.
@export var animation_name: StringName = &""

@export_group("Timing (초)")
@export var telegraph_time: float = 1.0
## 예고가 끝난 뒤 히트박스가 켜지는 시점
@export var active_start: float = 0.0
## 예고가 끝난 뒤 히트박스가 꺼지는 시점
@export var active_end: float = 0.3
## 히트박스가 꺼진 뒤 다음 행동까지 (플레이어 반격 틈)
@export var recovery_time: float = 1.0

@export_group("Hit")
@export var damage: float = 20.0
## 플레이어에게 주는 경직치 (P7 피격 경직에서 사용)
@export var stagger: float = 20.0

@export_group("Selection")
## 대상과의 거리가 이 범위일 때만 선택
@export var min_range: float = 0.0
@export var max_range: float = 10.0
## 같은 조건이면 가중치 비율로 무작위 선택
@export var weight: float = 1.0
## 한 번 쓴 뒤 다시 고를 수 있을 때까지 (초)
@export var cooldown: float = 0.0
## 이 페이즈 범위에서만 사용 (1부터)
@export var min_phase: int = 1
@export var max_phase: int = 99

@export_group("Motion")
## 예고 동안 대상 쪽으로 몸을 돌림
@export var track_target_during_telegraph: bool = true
## 히트박스 활성 동안 정면으로 이 속도만큼 돌진 (0이면 제자리)
@export var lunge_speed: float = 0.0


func get_total_time() -> float:
	return telegraph_time + active_end + recovery_time


func is_usable(distance: float, phase: int) -> bool:
	return distance >= min_range and distance <= max_range and phase >= min_phase and phase <= max_phase
