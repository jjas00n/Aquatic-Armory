class_name PlayerController
extends Node
## 플레이어 입력 → 부모 Creature의 SwimMotor로 의도 전달.
## Creature의 자식으로 둔다.
##   마우스 = 시선(yaw/pitch), W = 전진 (위/아래는 고개를 들고 숙여서), A/D = 좌우 선회
##   Shift = 누르는 동안 대시 (떼면 중단, 지금은 dash_enabled = false로 꺼 둠), Space = 회피, S = 후진 수영 (무기 동작 창 안이면 무기 동작)
##   좌클릭 = 공격, Q = 특수 — 무기(WeaponBase)가 콤보 규칙을 정함, R = 회복
## 피격 경직(motor.is_stunned) 중엔 모든 행동 불가 — 버퍼에 남은 입력은 경직이 풀리면 실행.
## 회복 시전 중엔 이동만 (느리게), 공격·회피·대시 불가.
##   우클릭(누르는 동안) = 1인칭 조준, 휠클릭 = 록온 토글
## 록온 중: 몸이 대상을 향하고, A/D = 대상 주위 공전, W = 접근, 마우스 좌우 = 부위 전환.
## 회피·공격·특수·S는 입력 버퍼(input_buffer_time)로 "아직 못 하는 순간"에 누른 입력도 기억한다.
## 무기 동작 중(is_busy)엔 이동 입력을 막고, 회피는 무기가 허락하는 후반 구간에만 동작을 끊고 나간다.
## 대시는 누르고 있는 것 자체가 버퍼: 누른 채로 있으면 가능해지는 순간 시작 (한 번 누름에 한 번).

signal look_changed(yaw: float, pitch: float)

@export var mouse_sensitivity: float = 0.0025
@export var invert_y: bool = false
## A/D 선회 속도 (도/초)
@export var key_turn_rate_deg: float = 110.0
## 입력 버퍼 시간 (초). 아직 회피할 수 없을 때 누른 회피를 이 시간 동안 기억.
@export var input_buffer_time: float = 0.15
## Shift 대시 사용 (플레이 테스트: 너무 강해서 일단 끔. 코드·수치는 그대로 남아 있음)
@export var dash_enabled: bool = false
## S 후진 수영 속도 (전진 대비 비율)
@export var back_swim_ratio: float = 0.5
## A/D만 눌러도 앞으로 헤엄치며 돈다 (false면 제자리 선회)
@export var turn_moves_forward: bool = true
## 록온 중 몸을 대상 쪽으로 돌리는 최대 속도 (도/초)
@export var lock_turn_rate_deg: float = 360.0
## 록온 공전 중 반지름 유지 보정 세기 (거리 오차 1m당 전후 입력)
@export var orbit_radius_correction: float = 0.5
@export var camera_rig_path: NodePath = ^"../CameraRig"
@export var lock_on_path: NodePath = ^"../LockOn"

var creature: Creature
var look_yaw: float = 0.0
var look_pitch: float = 0.0

var camera_rig: CameraRig
var lock_on: LockOn

var _buffer: InputBuffer
var _orbit_radius: float = -1.0  # 공전 시작 시 거리 (-1 = 공전 중 아님)
var _dash_press_used: bool = false  # 이번 Shift 누름으로 이미 대시했는가
var _back_press_used: bool = false  # 이번 S 누름을 무기 동작에 썼는가 (떼기 전엔 후진 안 함)


func _ready() -> void:
	creature = get_parent() as Creature
	if creature == null:
		push_error("[PlayerController] 부모가 Creature가 아님")
		set_process(false)
		set_physics_process(false)
		return
	creature.is_player = true
	creature.add_to_group(&"player")
	_buffer = InputBuffer.new(input_buffer_time)
	if not creature.is_node_ready():
		await creature.ready  # 자식 _ready가 부모보다 먼저 → 부모 컴포넌트 준비 대기
	look_yaw = creature.motor.body_yaw
	look_pitch = creature.motor.body_pitch
	camera_rig = get_node(camera_rig_path) as CameraRig
	lock_on = get_node(lock_on_path) as LockOn
	lock_on.setup(creature, camera_rig.camera)
	camera_rig.setup(creature, self, lock_on)
	creature.teleported.connect(_on_teleported)
	if creature.weapon != null:
		creature.weapon.focus_getter = _get_focus
		creature.weapon.camera_kick.connect(camera_rig.kick)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	var captured: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseMotion and captured and lock_on != null and lock_on.is_locked():
		# 록온 중: 시선은 대상 고정, 마우스 좌우는 부위 전환
		lock_on.add_switch_input((event as InputEventMouseMotion).relative.x)
	elif event is InputEventMouseMotion and captured:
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
	if creature.motor == null or lock_on == null:
		return
	if Input.is_action_just_pressed(&"lock_on"):
		lock_on.toggle()
	camera_rig.aiming = Input.is_action_pressed(&"aim")
	var turn: float = Input.get_axis(&"turn_left", &"turn_right")
	if lock_on.is_locked():
		_move_locked(delta, turn)
	else:
		_move_free(delta, turn)
	_handle_actions(delta, turn)


## 평소: A/D = 선회(돌면서 전진), W = 전진
func _move_free(delta: float, turn: float) -> void:
	_orbit_radius = -1.0
	# A/D: 시선과 몸통을 함께 돌림 (뗀 즉시 선회 멈춤)
	if turn != 0.0:
		var amount: float = -turn * deg_to_rad(key_turn_rate_deg) * delta
		look_yaw = wrapf(look_yaw + amount, -PI, PI)
		creature.motor.turn_yaw(amount)
		look_changed.emit(look_yaw, look_pitch)
	var forward: float = Input.get_action_strength(&"swim_forward")
	var back: float = _get_back_input()
	if turn_moves_forward and back <= 0.0:
		forward = maxf(forward, absf(turn))
	forward -= back * back_swim_ratio
	creature.motor.move_input = Vector3.ZERO if _weapon_busy() else Vector3(0.0, 0.0, forward)
	creature.motor.set_look(look_yaw, look_pitch)


## 록온: 몸은 대상(부위)을 향하고, A/D = 공전(반지름 유지), W = 접근
func _move_locked(delta: float, turn: float) -> void:
	var motor: SwimMotor = creature.motor
	var to_target: Vector3 = lock_on.get_point_position() - creature.global_position
	var dist: float = to_target.length()
	if dist > 0.01:
		var d: Vector3 = to_target / dist
		look_yaw = atan2(-d.x, -d.z)
		look_pitch = clampf(asin(d.y), -SwimMotor.MAX_PITCH, SwimMotor.MAX_PITCH)
		# 몸통 yaw를 대상 쪽으로 빠르게 (공전 중 옆걸음 방향이 어긋나지 않게)
		var max_step: float = deg_to_rad(lock_turn_rate_deg) * delta
		motor.turn_yaw(clampf(wrapf(look_yaw - motor.body_yaw, -PI, PI), -max_step, max_step))
		look_changed.emit(look_yaw, look_pitch)
	var forward: float = Input.get_action_strength(&"swim_forward") - _get_back_input() * back_swim_ratio
	var radial: float = 0.0
	if turn != 0.0 and forward == 0.0:
		if _orbit_radius < 0.0:
			_orbit_radius = dist
		radial = clampf((dist - _orbit_radius) * orbit_radius_correction, -1.0, 1.0)
	else:
		_orbit_radius = -1.0
	motor.move_input = Vector3.ZERO if _weapon_busy() else Vector3(turn, 0.0, forward + radial)
	motor.set_look(look_yaw, look_pitch)


func _on_teleported() -> void:
	look_yaw = creature.motor.body_yaw
	look_pitch = creature.motor.body_pitch
	lock_on.release()
	_orbit_radius = -1.0
	_dash_press_used = Input.is_action_pressed(&"dash")
	_back_press_used = Input.is_action_pressed(&"swim_back")


func _weapon_busy() -> bool:
	return creature.weapon != null and creature.weapon.is_busy()


## S 후진 입력 (무기 동작에 쓴 누름은 뗄 때까지 무시)
func _get_back_input() -> float:
	return 0.0 if _back_press_used else Input.get_action_strength(&"swim_back")


## 무기가 노리는 지점: 록온 중이면 록온 부위
func _get_focus() -> Variant:
	if lock_on != null and lock_on.is_locked():
		return lock_on.get_point_position()
	return null


## 회피·대시·무기. 눌린 순간 버퍼에 넣고 실행 가능해지면 꺼내 실행.
func _handle_actions(delta: float, turn: float) -> void:
	var motor: SwimMotor = creature.motor
	var weapon: WeaponBase = creature.weapon
	_buffer.tick(delta)
	for action: StringName in [&"dodge", &"attack", &"special", &"swim_back", &"heal"]:
		if Input.is_action_just_pressed(action):
			_buffer.push(action)
	if not Input.is_action_pressed(&"swim_back"):
		_back_press_used = false

	if motor.is_stunned() or creature.is_dead():
		motor.stop_dash()
		return
	if _buffer.has(&"heal") and creature.heal.try_start():
		_buffer.consume(&"heal")
	var healing: bool = creature.heal.is_casting()

	if weapon != null and not healing:
		if _buffer.has(&"swim_back") and weapon.try_back():
			_buffer.consume(&"swim_back")
			_back_press_used = true
		if _buffer.has(&"attack") and weapon.try_attack():
			_buffer.consume(&"attack")
		if _buffer.has(&"special") and weapon.try_special():
			_buffer.consume(&"special")

	if _buffer.has(&"dodge") and motor.can_dodge() and not healing:
		var busy: bool = weapon != null and weapon.is_busy()
		if not busy or weapon.can_dodge_cancel():
			_buffer.consume(&"dodge")
			if busy:
				weapon.cancel()
			# 방향: W = 앞, A/D = 옆, 입력 없으면 뒤 (SwimMotor가 처리)
			motor.dodge(Vector3(turn, 0.0, Input.get_action_strength(&"swim_forward")))

	# 대시: 누르고 있는 동안만. 떼면 중단. 최대 시간으로 끝났으면 다시 눌러야 재시작.
	# 무기 동작 중엔 시작 안 함 (누른 채로 있으면 동작이 끝난 뒤 시작)
	if not dash_enabled or not Input.is_action_pressed(&"dash"):
		_dash_press_used = false
		motor.stop_dash()
	elif not _dash_press_used and not _weapon_busy() and not healing and motor.can_dash():
		_dash_press_used = true
		motor.start_dash()
