extends Node3D
## 테스트용 록온 대상 (group "lockable"). 중심 주위를 돌고 위아래로 오르내린다.
## 자식 LockOnPoint(Head/Tail)로 부위 전환을 시험한다.

@export var orbit_radius: float = 4.0
## 초당 회전 (rad/s). 0이면 제자리.
@export var orbit_speed: float = 0.5
@export var bob_height: float = 1.5
@export var bob_speed: float = 0.8

var _center: Vector3
var _t: float = 0.0


func _ready() -> void:
	add_to_group(&"lockable")
	_center = position


func _physics_process(delta: float) -> void:
	_t += delta
	var angle: float = _t * orbit_speed
	position = _center + Vector3(cos(angle) * orbit_radius, sin(_t * bob_speed) * bob_height, sin(angle) * orbit_radius)
	# 진행 방향을 바라보게 (머리 = -Z)
	var vel: Vector3 = Vector3(-sin(angle), 0.0, cos(angle)) * orbit_speed
	if vel.length_squared() > 0.0001:
		look_at(global_position + vel, Vector3.UP)
