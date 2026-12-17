class_name PlayerController
extends Node
## 플레이어 입력 → 부모 Creature의 SwimMotor로 의도 전달.
## Creature의 자식으로 둔다.
##   마우스 = 시선(yaw/pitch), W = 전진 (위/아래는 고개를 들고 숙여서), A/D = 좌우 선회
##   Shift = 누르는 동안 대시 (떼면 중단), Space = 회피, S = 예약(추후 기능)
## 회피는 입력 버퍼(input_buffer_time)로 "아직 못 하는 순간"에 누른 입력도 기억한다.
## 대시는 누르고 있는 것 자체가 버퍼: 누른 채로 있으면 가능해지는 순간 시작 (한 번 누름에 한 번).

signal look_changed(yaw: float, pitch: float)

@export var mouse_sensitivity: float = 0.0025
@export var invert_y: bool = false
## A/D 선회 속도 (도/초)
@export var key_turn_rate_deg: float = 110.0
## 입력 버퍼 시간 (초). 아직 회피할 수 없을 때 누른 회피를 이 시간 동안 기억.
@export var input_buffer_time: float = 0.15
## A/D만 눌러도 앞으로 헤엄치며 돈다 (false면 제자리 선회)
@export var turn_moves_forward: bool = true
## 임시 추적 카메라 (P3에서 카메라 리그로 교체 예정)
@export var camera_pivot_path: NodePath = ^"../CameraPivot"

var creature: Creature
var look_yaw: float = 0.0
var look_pitch: float = 0.0

var _camera_pivot: Node3D
var _buffer: InputBuffer
var _dash_press_used: bool = false  # 이번 Shift 누름으로 이미 대시했는가


func _ready() -> void:
	creature = get_parent() as Creature
	if creature == null:
		push_error("[PlayerController] 부모가 Creature가 아님")
		set_process(false)
		set_physics_process(false)
		return
	creature.is_player = true
	_buffer = InputBuffer.new(input_buffer_time)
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
	# A/D: 시선과 몸통을 함께 돌림 (뗀 즉시 선회 멈춤)
	var turn: float = Input.get_axis(&"turn_left", &"turn_right")
	if turn != 0.0:
		var amount: float = -turn * deg_to_rad(key_turn_rate_deg) * delta
		look_yaw = wrapf(look_yaw + amount, -PI, PI)
		creature.motor.turn_yaw(amount)
		look_changed.emit(look_yaw, look_pitch)
	var forward: float = Input.get_action_strength(&"swim_forward")
	if turn_moves_forward:
		forward = maxf(forward, absf(turn))
	creature.motor.move_input = Vector3(0.0, 0.0, forward)
	creature.motor.set_look(look_yaw, look_pitch)
	_handle_actions(delta, turn)


## 회피·대시. 회피는 눌린 순간 버퍼에 넣고 실행 가능해지면 꺼내 실행.
func _handle_actions(delta: float, turn: float) -> void:
	var motor: SwimMotor = creature.motor
	_buffer.tick(delta)
	if Input.is_action_just_pressed(&"dodge"):
		_buffer.push(&"dodge")

	if _buffer.has(&"dodge") and motor.can_dodge():
		_buffer.consume(&"dodge")
		# 방향: W = 앞, A/D = 옆, 입력 없으면 뒤 (SwimMotor가 처리)
		motor.dodge(Vector3(turn, 0.0, Input.get_action_strength(&"swim_forward")))

	# 대시: 누르고 있는 동안만. 떼면 중단. 최대 시간으로 끝났으면 다시 눌러야 재시작.
	if not Input.is_action_pressed(&"dash"):
		_dash_press_used = false
		motor.stop_dash()
	elif not _dash_press_used and motor.can_dash():
		_dash_press_used = true
		motor.start_dash()


func _process(_delta: float) -> void:
	if _camera_pivot == null:
		return
	# 카메라는 몸통이 아니라 "시선"을 즉시 따라감 → 몸통이 늦게 도는 게 보임
	_camera_pivot.global_position = creature.global_position
	_camera_pivot.global_basis = Basis.from_euler(Vector3(look_pitch, look_yaw, 0.0))
