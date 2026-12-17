class_name PlayerController
extends Node
## 플레이어 입력 → 부모 Creature의 SwimMotor로 의도 전달.
## Creature의 자식으로 둔다.
##   마우스 = 시선(yaw/pitch), W = 전진, A/D = 좌우 선회, Space/Ctrl = 상승/하강
##   Shift = 누르는 동안 대시 (떼면 중단), S = 예약(추후 기능)

signal look_changed(yaw: float, pitch: float)

@export var mouse_sensitivity: float = 0.0025
@export var invert_y: bool = false
## A/D 선회 속도 (도/초, 레벨 1 기준. 몸이 커지면 선회력 비율만큼 느려짐)
@export var key_turn_rate_deg: float = 110.0
## A/D만 눌러도 앞으로 헤엄치며 돈다 (false면 제자리 선회)
@export var turn_moves_forward: bool = true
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


func _physics_process(delta: float) -> void:
	if creature.motor == null:
		return
	# A/D: 시선과 몸통을 함께 돌림 (뗀 즉시 선회 멈춤). 몸이 커지면 선회력 비율만큼 느려짐.
	var turn: float = Input.get_axis(&"turn_left", &"turn_right")
	if turn != 0.0:
		var size_ratio: float = creature.get_turn_speed() / creature.data.turn_speed
		var amount: float = -turn * deg_to_rad(key_turn_rate_deg) * size_ratio * delta
		look_yaw = wrapf(look_yaw + amount, -PI, PI)
		creature.motor.turn_yaw(amount)
		look_changed.emit(look_yaw, look_pitch)
	var forward: float = Input.get_action_strength(&"swim_forward")
	if turn_moves_forward:
		forward = maxf(forward, absf(turn))
	creature.motor.move_input = Vector3(0.0, Input.get_axis(&"descend", &"ascend"), forward)
	creature.motor.set_look(look_yaw, look_pitch)
	# 대시: 누르는 순간 시작, 떼면 중단 (최대 시간으로 끝났으면 다시 눌러야 재시작)
	if Input.is_action_just_pressed(&"dash"):
		creature.motor.start_dash()
	elif not Input.is_action_pressed(&"dash"):
		creature.motor.stop_dash()


func _process(_delta: float) -> void:
	if _camera_pivot == null:
		return
	# 카메라는 몸통이 아니라 "시선"을 즉시 따라감 → 몸통이 늦게 도는 게 보임
	_camera_pivot.global_position = creature.global_position
	_camera_pivot.global_basis = Basis.from_euler(Vector3(look_pitch, look_yaw, 0.0))
