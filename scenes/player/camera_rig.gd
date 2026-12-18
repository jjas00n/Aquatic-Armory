class_name CameraRig
extends Node3D
## 플레이어 카메라.
##   3인칭(기본): SpringArm3D가 world(1)·boss 몸통(3)에 닿으면 카메라를 당김 (보스 몸 속으로 안 들어감).
##   조준(aim): 눈 위치 1인칭으로 aim_blend_time 동안 보간. 몸 메시는 숨기고 부리만 보임.
##   록온: 플레이어 뒤에서 대상 쪽을 봄. 대상이 위/아래로 가도 피치 자동 보정, 대상이 화면 중앙~위쪽.
## top_level 노드라 플레이어 회전을 따라가지 않고, 매 프레임 위치·방향을 직접 정한다.

@export var arm_length: float = 4.5
## 피벗 높이 (몸 중심에서 위로, 몸 크기 배율 적용)
@export var height_offset: float = 0.9
## 3인칭에서 카메라를 살짝 내려다보게
@export var tilt_deg: float = 8.0
@export var aim_blend_time: float = 0.2
## 록온 중 카메라를 이만큼 더 내려다봄 → 대상이 화면 위쪽에 옴
@export var lock_pitch_offset_deg: float = 12.0
## 록온 카메라 방향 추적 속도 (클수록 빠름)
@export var lock_follow_rate: float = 10.0
@export var max_pitch_deg: float = 80.0
## 흔들림이 사라지는 시간 (초)
@export var shake_time: float = 0.2
## FOV 킥이 돌아오는 속도 (클수록 빠름)
@export var fov_return_rate: float = 6.0

var aiming: bool = false

var creature: Creature
var controller: PlayerController
var lock_on: LockOn

var _aim_t: float = 0.0
var _cam_yaw: float = 0.0
var _cam_pitch: float = 0.0
var _lock_offset: float = 0.0
var _first_person_shown: bool = false
var _base_fov: float = 75.0
var _fov_add: float = 0.0
var _shake_strength: float = 0.0
var _shake_left: float = 0.0

@onready var arm: SpringArm3D = $SpringArm3D
@onready var arm_end: Marker3D = $SpringArm3D/ArmEnd
@onready var camera: Camera3D = $Camera3D
@onready var lock_marker: MeshInstance3D = $LockMarker


func setup(owner_creature: Creature, owner_controller: PlayerController, owner_lock_on: LockOn) -> void:
	creature = owner_creature
	controller = owner_controller
	lock_on = owner_lock_on
	arm.add_excluded_object(creature.get_rid())
	_cam_yaw = controller.look_yaw
	_cam_pitch = controller.look_pitch
	camera.current = true
	_base_fov = camera.fov
	_update_rig(0.0)


## 타격감: 흔들림(m) + FOV 순간 확대(도). 무기 camera_kick 시그널에 연결.
func kick(shake: float, fov_add: float) -> void:
	if shake > 0.0:
		_shake_strength = maxf(_shake_strength if _shake_left > 0.0 else 0.0, shake)
		_shake_left = shake_time
	if fov_add > 0.0:
		_fov_add = maxf(_fov_add, fov_add)


func is_first_person() -> bool:
	return _aim_t >= 0.5


func get_aim_blend() -> float:
	return _aim_t


func _process(delta: float) -> void:
	if creature == null:
		return
	_update_rig(delta)


func _update_rig(delta: float) -> void:
	var size: float = creature.get_size()
	var locked: bool = lock_on.is_locked()
	var pivot: Vector3 = creature.global_position + Vector3.UP * height_offset * size

	# 카메라 방향: 평소엔 시선 그대로(즉시), 록온 중엔 대상 쪽으로 부드럽게
	var max_pitch: float = deg_to_rad(max_pitch_deg)
	if locked:
		var to_target: Vector3 = lock_on.get_point_position() - pivot
		if to_target.length_squared() > 0.0001:
			var d: Vector3 = to_target.normalized()
			var w: float = 1.0 - exp(-lock_follow_rate * delta) if delta > 0.0 else 1.0
			_cam_yaw = lerp_angle(_cam_yaw, atan2(-d.x, -d.z), w)
			_cam_pitch = lerpf(_cam_pitch, clampf(asin(d.y), -max_pitch, max_pitch), w)
	else:
		_cam_yaw = controller.look_yaw
		_cam_pitch = controller.look_pitch
	var offset_target: float = deg_to_rad(lock_pitch_offset_deg) if locked else 0.0
	_lock_offset = lerpf(_lock_offset, offset_target, 1.0 - exp(-8.0 * delta)) if delta > 0.0 else offset_target

	var rig_basis: Basis = Basis.from_euler(Vector3(clampf(_cam_pitch - _lock_offset, -max_pitch, max_pitch), _cam_yaw, 0.0))
	global_position = pivot
	global_basis = rig_basis
	arm.spring_length = arm_length * size

	# 3인칭 / 1인칭 목표 트랜스폼을 aim 비율로 보간
	_aim_t = move_toward(_aim_t, 1.0 if aiming else 0.0, delta / maxf(0.01, aim_blend_time)) if delta > 0.0 else _aim_t
	var third: Transform3D = Transform3D(rig_basis * Basis.from_euler(Vector3(-deg_to_rad(tilt_deg), 0.0, 0.0)),
		arm_end.global_position)
	var look_basis: Basis = rig_basis if locked else Basis.from_euler(Vector3(controller.look_pitch, controller.look_yaw, 0.0))
	var first: Transform3D = Transform3D(look_basis, creature.eye.global_position)
	var t: float = smoothstep(0.0, 1.0, _aim_t)
	camera.global_transform = third.interpolate_with(first, t)
	_apply_kick(delta)

	var fp: bool = is_first_person()
	if fp != _first_person_shown:
		_first_person_shown = fp
		creature.set_first_person_view(fp)

	lock_marker.visible = locked
	if locked:
		lock_marker.global_position = lock_on.get_point_position()


func _apply_kick(delta: float) -> void:
	if _shake_left > 0.0:
		_shake_left = maxf(0.0, _shake_left - delta)
		var k: float = _shake_strength * (_shake_left / maxf(0.01, shake_time))
		camera.global_position += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * k
	if delta > 0.0:
		_fov_add = lerpf(_fov_add, 0.0, 1.0 - exp(-fov_return_rate * delta))
	camera.fov = _base_fov + _fov_add
