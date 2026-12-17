class_name SwimMotor
extends Node
## 수중 6자유도 이동 (플레이어·AI 공통). 컨트롤러는 "의도"만 넣는다:
##   move_input  : 로컬 입력 (x = 오른쪽, y = 위(월드), z = 앞), 각 -1..1
##   set_look()  : 바라보고 싶은 yaw/pitch → 몸통이 선회력만큼 부드럽게 따라감
##   try_dash()  : 스태미나·쿨다운 확인 후 순간 가속
## roll은 항상 0 (멀미 방지). 수치는 전부 CreatureData에서 읽는다.

signal dashed
signal stamina_changed(current: float, maximum: float)

const MAX_PITCH: float = deg_to_rad(80.0)

## 이 속도 아래로 떨어지면 완전히 멈춤 (미세 떨림 방지)
@export var stop_threshold: float = 0.05

var move_input: Vector3 = Vector3.ZERO
var target_yaw: float = 0.0
var target_pitch: float = 0.0
var body_yaw: float = 0.0
var body_pitch: float = 0.0
var stamina: float = 100.0

var _creature: Creature
var _dash_timer: float = 0.0


func setup(creature: Creature) -> void:
	_creature = creature
	stamina = creature.data.max_stamina
	var euler: Vector3 = creature.global_basis.get_euler()
	body_yaw = euler.y
	body_pitch = clampf(euler.x, -MAX_PITCH, MAX_PITCH)
	target_yaw = body_yaw
	target_pitch = body_pitch
	stamina_changed.emit(stamina, creature.data.max_stamina)


func set_look(yaw: float, pitch: float) -> void:
	target_yaw = yaw
	target_pitch = clampf(pitch, -MAX_PITCH, MAX_PITCH)


## 바라보고 싶은 방향(월드)으로 시선 설정. AI용.
func look_toward(direction: Vector3) -> void:
	if direction.length_squared() < 0.0001:
		return
	var d: Vector3 = direction.normalized()
	set_look(atan2(-d.x, -d.z), asin(clampf(d.y, -1.0, 1.0)))


func try_dash() -> bool:
	if _creature == null or _creature.is_dead():
		return false
	var data: CreatureData = _creature.data
	if _dash_timer > 0.0 or stamina < data.dash_stamina_cost:
		return false
	stamina -= data.dash_stamina_cost
	_dash_timer = data.dash_cooldown
	var dir: Vector3 = -Basis.from_euler(Vector3(target_pitch, target_yaw, 0.0)).z
	var along: float = maxf(0.0, _creature.velocity.dot(dir))
	_creature.velocity = dir * maxf(data.dash_speed, along)
	dashed.emit()
	stamina_changed.emit(stamina, data.max_stamina)
	return true


func is_dashing() -> bool:
	return _creature != null and _creature.velocity.length() > _creature.data.max_speed + 0.1


func get_dash_cooldown_ratio() -> float:
	if _creature == null or _creature.data.dash_cooldown <= 0.0:
		return 0.0
	return _dash_timer / _creature.data.dash_cooldown


func _physics_process(delta: float) -> void:
	if _creature == null:
		return
	_dash_timer = maxf(0.0, _dash_timer - delta)
	var intent: Vector3 = Vector3.ZERO if _creature.is_dead() else move_input
	_update_rotation(delta)
	_update_velocity(intent, delta)
	_regen_stamina(delta)
	_creature.move_and_slide()


func _update_rotation(delta: float) -> void:
	var weight: float = 1.0 - exp(-_creature.get_turn_speed() * delta)
	body_yaw = lerp_angle(body_yaw, target_yaw, weight)
	body_pitch = lerpf(body_pitch, target_pitch, weight)
	# Basis.from_euler 기본 순서 YXZ: yaw → pitch, roll(z) = 0 고정
	_creature.global_basis = Basis.from_euler(Vector3(body_pitch, body_yaw, 0.0))


func _update_velocity(intent: Vector3, delta: float) -> void:
	var data: CreatureData = _creature.data
	var b: Basis = _creature.global_basis
	var wish: Vector3 = b.x * intent.x + Vector3.UP * intent.y - b.z * intent.z
	if wish.length_squared() > 1.0:
		wish = wish.normalized()
	var v: Vector3 = _creature.velocity
	if wish.length_squared() > 0.0001 and v.length() <= data.max_speed + 0.01:
		# 추진: 목표 속도로 가속 (방향 전환도 같은 가속도로)
		v = v.move_toward(wish * data.max_speed, data.acceleration * delta)
	else:
		# 관성 + 물 저항: 손 뗐거나 대시로 최고속도를 넘었을 때 지수 감속
		v *= exp(-data.water_drag * delta)
		if v.length() < stop_threshold:
			v = Vector3.ZERO
	_creature.velocity = v


func _regen_stamina(delta: float) -> void:
	var max_stamina: float = _creature.data.max_stamina
	if _dash_timer > 0.0 or stamina >= max_stamina:
		return
	stamina = minf(max_stamina, stamina + _creature.data.stamina_regen * delta)
	stamina_changed.emit(stamina, max_stamina)
