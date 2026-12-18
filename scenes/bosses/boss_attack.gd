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
## 애니메이션 이름. 비우면 "attack_<rig_name>". 그 이름의 애니메이션이 없으면 Boss가 타이밍으로 자동 생성.
## 리그 하나를 여러 패턴이 같이 쓰면 (작살 던지기/뽑기) 패턴마다 다른 이름을 꼭 지정.
@export var animation_name: StringName = &""

@export_group("Timing (초)")
@export var telegraph_time: float = 1.0
## 예고가 끝난 뒤 히트박스가 켜지는 시점
@export var active_start: float = 0.0
## 예고가 끝난 뒤 히트박스가 꺼지는 시점
@export var active_end: float = 0.3
## 히트박스가 꺼진 뒤 다음 행동까지 (플레이어 반격 틈)
@export var recovery_time: float = 1.0
## 여러 번 치는 패턴: 타격 구간들 (x = 시작, y = 끝, z = 피해 배율; 예고 끝 기준 초).
## 비우면 active_start ~ active_end 한 번. 채우면 active_start/active_end는 무시하고 첫 시작 ~ 마지막 끝을 공격 구간으로 씀.
@export var active_windows: PackedVector3Array = PackedVector3Array()

@export_group("Hit")
@export var damage: float = 20.0
## 플레이어에게 주는 경직치 (P7 피격 경직에서 사용)
@export var stagger: float = 20.0

@export_group("Selection")
## 대상과의 거리가 이 범위일 때만 선택
@export var min_range: float = 0.0
@export var max_range: float = 10.0
## 대상이 보스 정면에서 몇 도 옆에 있을 때만 선택 (수평 각도, 0 = 정면, 90 = 옆구리, 180 = 등 뒤)
@export_range(0.0, 180.0) var min_angle_deg: float = 0.0
@export_range(0.0, 180.0) var max_angle_deg: float = 180.0
## 같은 조건이면 가중치 비율로 무작위 선택
@export var weight: float = 1.0
## 한 번 쓴 뒤 다시 고를 수 있을 때까지 (초)
@export var cooldown: float = 0.0
## false면 거리 판정으로 고르지 않음 (다른 패턴의 follow_up 전용)
@export var selectable: bool = true
## 이 패턴이 끝나면 (후딜 뒤) 곧바로 이어지는 패턴 (예: 작살 던지기 → 작살 뽑기). 거리·쿨다운 무시
@export var follow_up: BossAttack
## 이 페이즈 범위에서만 사용 (1부터)
@export var min_phase: int = 1
@export var max_phase: int = 99

@export_group("Motion")
## 예고 동안 대상 쪽으로 몸을 돌림
@export var track_target_during_telegraph: bool = true
## 히트박스 활성 동안 정면으로 이 속도만큼 돌진 (0이면 제자리)
@export var lunge_speed: float = 0.0


func get_total_time() -> float:
	return telegraph_time + get_active_end() + recovery_time


## 타격 구간 목록 (x 시작, y 끝, z 피해 배율)
func get_windows() -> PackedVector3Array:
	if active_windows.is_empty():
		return PackedVector3Array([Vector3(active_start, active_end, 1.0)])
	return active_windows


func get_active_start() -> float:
	return get_windows()[0].x


func get_active_end() -> float:
	var end: float = 0.0
	for w: Vector3 in get_windows():
		end = maxf(end, w.y)
	return end


## 예고 끝 기준 t초가 타격 구간 안인가
func is_in_window(t: float) -> bool:
	for w: Vector3 in get_windows():
		if t >= w.x and t < w.y:
			return true
	return false


## angle_deg: 보스 정면 기준 대상의 수평 각도 (0~180)
func is_usable(distance: float, phase: int, angle_deg: float = 0.0) -> bool:
	return (selectable and distance >= min_range and distance <= max_range
		and phase >= min_phase and phase <= max_phase
		and angle_deg >= min_angle_deg and angle_deg <= max_angle_deg)
