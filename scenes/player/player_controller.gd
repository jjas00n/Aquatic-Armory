class_name PlayerController
extends Node
## 플레이어 입력 → 부모 Creature의 SwimMotor로 의도 전달.
## Creature의 자식으로 둔다. 마우스 = 시선(yaw/pitch), WASD/Space/Ctrl = 이동, Shift = 대시.

signal look_changed(yaw: float, pitch: float)

@export var mouse_sensitivity: float = 0.0025
@export var invert_y: bool = false
## 임시 추적 카메라 (P3에서 카메라 리그로 교체 예정)
@export var camera_pivot_path: NodePath = ^"../CameraPivot"

var creature: Creature
var look_yaw: float = 0.0
var look_pitch: float = 0.0

var _camera_pivot: Node3D


func _ready() -> void:
	creature = get_parent() as Creature
	if creature == null:
		push_error("[PlayerController] 부모가 Creature가 아님")
		set_process(false)
		set_physics_process(false)
		return
	creature.is_player = true
	if not creature.is_node_ready():
		await creature.ready  # 자식 _ready가 부모보다 먼저 → 부모 컴포넌트 준비 대기
	_camera_pivot = get_node_or_null(camera_pivot_path) as Node3D
	look_yaw = creature.motor.body_yaw
	look_pitch = creature.motor.body_pitch
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	var captured: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and captured:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		look_yaw = wrapf(look_yaw - motion.relative.x * mouse_sensitivity, -PI, PI)
		var dy: float = motion.relative.y * mouse_sensitivity * (-1.0 if invert_y else 1.0)
		look_pitch = clampf(look_pitch - dy, -SwimMotor.MAX_PITCH, SwimMotor.MAX_PITCH)
		look_changed.emit(look_yaw, look_pitch)
	elif event.is_action_pressed("pause"):
		# P9 일시정지 메뉴 전까지: Esc = 마우스 풀기
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.is_pressed() and not captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("dash") and captured:
		creature.motor.try_dash()


func _physics_process(_delta: float) -> void:
	creature.motor.move_input = Vector3(
		Input.get_axis(&"strafe_left", &"strafe_right"),
		Input.get_axis(&"descend", &"ascend"),
		Input.get_axis(&"swim_back", &"swim_forward"),
	)
	creature.motor.set_look(look_yaw, look_pitch)


func _process(_delta: float) -> void:
	if _camera_pivot == null:
		return
	# 카메라는 몸통이 아니라 "시선"을 즉시 따라감 → 몸통이 늦게 도는 게 보임
	_camera_pivot.global_position = creature.global_position
	_camera_pivot.global_basis = Basis.from_euler(Vector3(look_pitch, look_yaw, 0.0))
