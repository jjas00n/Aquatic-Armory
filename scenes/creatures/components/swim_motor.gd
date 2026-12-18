class_name SwimMotor
extends Node
## 수중 6자유도 이동 (플레이어·AI 공통). 컨트롤러는 "의도"만 넣는다:
##   move_input   : 로컬 입력 (x = 오른쪽, y = 위(월드), z = 앞), 각 -1..1
##   set_look()   : 바라보고 싶은 yaw/pitch → 몸통이 선회력만큼 부드럽게 따라감
##   start_dash() / stop_dash() : 누르는 동안 유지되는 대시 (무적 없음)
##   dodge(dir)   : 순간 돌진 + 무적 프레임
##   set_external_velocity() : 무기 동작(돌진·후퇴) 동안 속도를 직접 지정 (수영·대시·회피 대신)
##   stun(time, knockback)   : 피격 경직 — 넉백 속도로 밀려나며 조작 불가
##   speed_multiplier        : 수영 최고 속도 배율 (회복 시전 중 0.5 등)
## 스태미나는 Creature의 공용 StaminaComponent에서 소모한다.
## roll은 항상 0 (멀미 방지). 수치는 전부 CreatureData에서 읽는다.

signal dash_started
signal dash_ended
signal dodge_started(direction: Vector3)
signal dodge_ended
signal iframes_changed(active: bool)

const MAX_PITCH: float = deg_to_rad(80.0)

## 이 속도 아래로 떨어지면 완전히 멈춤 (미세 떨림 방지)
@export var stop_threshold: float = 0.05
## 경직 중 넉백 감속 (클수록 빨리 멈춤)
@export var stun_drag: float = 6.0

## 수영 최고 속도 배율 (회복 시전 중 등)
var speed_multiplier: float = 1.0

var move_input: Vector3 = Vector3.ZERO
var target_yaw: float = 0.0
var target_pitch: float = 0.0
var body_yaw: float = 0.0
var body_pitch: float = 0.0

var _creature: Creature
var _dashing: bool = false
var _dash_time: float = 0.0
var _dash_cooldown: float = 0.0
var _dodging: bool = false
var _dodge_dir: Vector3 = Vector3.ZERO
var _dodge_remaining: float = 0.0
var _dodge_cooldown: float = 0.0
var _iframe_timer: float = 0.0
var _dodge_exit_pending: bool = false
var _external_active: bool = false
var _external_velocity: Vector3 = Vector3.ZERO
var _stun_timer: float = 0.0


func setup(creature: Creature) -> void:
	_creature = creature
	var euler: Vector3 = creature.global_basis.get_euler()
	body_yaw = euler.y
	body_pitch = clampf(euler.x, -MAX_PITCH, MAX_PITCH)
	target_yaw = body_yaw
	target_pitch = body_pitch


## 순간이동·재시작 후: 현재 몸통 방향으로 시선을 맞추고 대시·회피·무적 상태를 초기화.
func sync_to_body() -> void:
	var euler: Vector3 = _creature.global_basis.get_euler()
	body_yaw = euler.y
	body_pitch = clampf(euler.x, -MAX_PITCH, MAX_PITCH)
	target_yaw = body_yaw
	target_pitch = body_pitch
	move_input = Vector3.ZERO
	_dashing = false
	_dodging = false
	_dodge_exit_pending = false
	_external_active = false
	_stun_timer = 0.0
	speed_multiplier = 1.0
	_dash_cooldown = 0.0
	_dodge_cooldown = 0.0
	if _iframe_timer > 0.0:
		_set_iframes(0.0)


func set_look(yaw: float, pitch: float) -> void:
	target_yaw = yaw
	target_pitch = clampf(pitch, -MAX_PITCH, MAX_PITCH)


## 시선과 몸통을 함께 즉시 돌림 (키보드 선회용: 지연 없이 정확히 돈 만큼만 돎).
func turn_yaw(amount: float) -> void:
	target_yaw = wrapf(target_yaw + amount, -PI, PI)
	body_yaw = wrapf(body_yaw + amount, -PI, PI)


## 바라보고 싶은 방향(월드)으로 시선 설정. AI용.
func look_toward(direction: Vector3) -> void:
	if direction.length_squared() < 0.0001:
		return
	var d: Vector3 = direction.normalized()
	set_look(atan2(-d.x, -d.z), asin(clampf(d.y, -1.0, 1.0)))


# --- 대시 ------------------------------------------------------------------

func can_dash() -> bool:
	return (_is_alive() and not _dashing and not _dodging and not _external_active and _stun_timer <= 0.0
		and _dash_cooldown <= 0.0
		and _creature.stamina.has(_creature.data.dash_stamina_cost))


## 대시 시작. 이후 stop_dash()를 부르거나 최대 시간·스태미나가 다 되면 끝난다.
func start_dash() -> bool:
	if not can_dash():
		return false
	var data: CreatureData = _creature.data
	_creature.stamina.try_consume(data.dash_stamina_cost)
	_dashing = true
	_dash_time = 0.0
	# 시작 방향: 옆 입력(록온 공전)이 있으면 그쪽, 아니면 시선 기준 (몸통이 덜 돌았어도 보는 쪽으로)
	var side: Vector3 = _get_strafe_direction()
	_creature.velocity = (side if side != Vector3.ZERO else get_look_forward()) * data.dash_speed
	dash_started.emit()
	return true


func stop_dash() -> void:
	if not _dashing:
		return
	_dashing = false
	_dash_cooldown = _creature.data.dash_cooldown
	dash_ended.emit()


func is_dashing() -> bool:
	return _dashing


func get_dash_cooldown_ratio() -> float:
	if _creature == null or _creature.data.dash_cooldown <= 0.0:
		return 0.0
	return _dash_cooldown / _creature.data.dash_cooldown


# --- 회피 ------------------------------------------------------------------

func can_dodge() -> bool:
	return (_is_alive() and not _dodging and _stun_timer <= 0.0 and _dodge_cooldown <= 0.0
		and _creature.stamina.has(_creature.data.dodge_stamina_cost))


## 회피. local_dir: 몸통 기준 방향 (x = 오른쪽, y = 위, z = 앞). 0이면 뒤로.
## 대시 중이면 대시를 끊고 회피한다.
func dodge(local_dir: Vector3) -> bool:
	if not can_dodge():
		return false
	var data: CreatureData = _creature.data
	_creature.stamina.try_consume(data.dodge_stamina_cost)
	stop_dash()
	var b: Basis = _creature.global_basis
	var dir: Vector3 = b.x * local_dir.x + b.y * local_dir.y - b.z * local_dir.z
	if dir.length_squared() < 0.0001:
		dir = b.z  # 입력 없으면 뒤로
	_dodge_dir = dir.normalized()
	_dodge_remaining = data.dodge_distance
	_dodging = true
	_set_iframes(data.dodge_iframes)
	dodge_started.emit(_dodge_dir)
	return true


func is_dodging() -> bool:
	return _dodging


func has_iframes() -> bool:
	return _iframe_timer > 0.0


# --- 무기 동작 ------------------------------------------------------------------

## 무기 동작 동안 이 속도로 직접 이동 (clear 전까지 매 프레임 유지). 대시는 끊는다.
func set_external_velocity(v: Vector3) -> void:
	if not _external_active:
		stop_dash()
	_external_active = true
	_external_velocity = v


## 직접 이동 끝. exit_velocity를 남기고 평소 수영(관성·저항)으로 돌아감.
func clear_external_velocity(exit_velocity: Vector3 = Vector3.ZERO) -> void:
	if not _external_active:
		return
	_external_active = false
	_creature.velocity = exit_velocity


func has_external_velocity() -> bool:
	return _external_active


## 무적 부여 (무기 회피 동작 등). 이미 더 긴 무적이 있으면 유지.
func grant_iframes(duration: float) -> void:
	if duration > _iframe_timer:
		_set_iframes(duration)


# --- 피격 경직 ----------------------------------------------------------------

## 경직: duration 동안 조작 불가, knockback 속도로 밀려남 (물 저항으로 감속). 대시·회피·무기 이동은 끊김.
func stun(duration: float, knockback: Vector3) -> void:
	stop_dash()
	if _dodging:
		_dodging = false
		_dodge_exit_pending = false
		_dodge_cooldown = _creature.data.dodge_cooldown
		dodge_ended.emit()
	_external_active = false
	_stun_timer = maxf(_stun_timer, duration)
	_creature.velocity = knockback


func is_stunned() -> bool:
	return _stun_timer > 0.0


# --- 물리 ------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _creature == null:
		return
	_dash_cooldown = maxf(0.0, _dash_cooldown - delta)
	_dodge_cooldown = maxf(0.0, _dodge_cooldown - delta)
	_tick_iframes(delta)
	if _creature.is_dead():
		stop_dash()
	var intent: Vector3 = Vector3.ZERO if _creature.is_dead() else move_input
	_update_rotation(delta)
	if _stun_timer > 0.0:
		_stun_timer = maxf(0.0, _stun_timer - delta)
		_creature.velocity *= exp(-stun_drag * delta)
	elif _external_active:
		_creature.velocity = _external_velocity
	elif _dodging:
		_update_dodge(delta)
	elif _dashing:
		_update_dash(delta)
	else:
		_update_swim(intent, delta)
	_creature.move_and_slide()
	if _dodge_exit_pending:
		# 회피 마지막 프레임 이동 후 속도를 확 줄임 (안 그러면 관성으로 한참 미끄러짐)
		_dodge_exit_pending = false
		_creature.velocity = _dodge_dir * _creature.data.dodge_exit_speed


func _update_rotation(delta: float) -> void:
	var weight: float = 1.0 - exp(-_creature.get_turn_speed() * delta)
	body_yaw = lerp_angle(body_yaw, target_yaw, weight)
	body_pitch = lerpf(body_pitch, target_pitch, weight)
	# Basis.from_euler 기본 순서 YXZ: yaw → pitch, roll(z) = 0 고정
	_creature.global_basis = Basis.from_euler(Vector3(body_pitch, body_yaw, 0.0))


func _update_dodge(delta: float) -> void:
	var data: CreatureData = _creature.data
	var speed: float = data.dodge_distance / maxf(0.01, data.dodge_duration)
	# 마지막 프레임은 남은 거리만큼만 → 총 이동 거리가 정확히 dodge_distance
	var step_speed: float = minf(speed, _dodge_remaining / delta)
	_creature.velocity = _dodge_dir * step_speed
	_dodge_remaining -= step_speed * delta
	if _dodge_remaining <= 0.001:
		_dodging = false
		_dodge_cooldown = data.dodge_cooldown
		_dodge_exit_pending = true
		dodge_ended.emit()


func _update_dash(delta: float) -> void:
	var data: CreatureData = _creature.data
	_dash_time += delta
	_creature.stamina.drain(data.dash_stamina_drain * delta)
	# 대시 중에는 최고 대시 속도 유지. 평소엔 몸통 정면 → 선회로 방향 조절.
	# 옆 입력(록온 중 A/D)이 있으면 입력 방향으로 → 몸은 대상을 보고 있으니 대상 주위를 빠르게 공전.
	var side: Vector3 = _get_strafe_direction()
	_creature.velocity = (side if side != Vector3.ZERO else -_creature.global_basis.z) * data.dash_speed
	if _dash_time >= data.dash_max_duration or _creature.stamina.current <= 0.0:
		stop_dash()


## move_input에 옆(x) 성분이 있을 때 그 입력 방향 (월드, 정규화). 없으면 ZERO.
## 평소 A/D는 선회라 x = 0 → 대시는 정면 그대로. 록온 중 A/D는 x = ±1 (공전).
func _get_strafe_direction() -> Vector3:
	if absf(move_input.x) < 0.01:
		return Vector3.ZERO
	var b: Basis = _creature.global_basis
	var dir: Vector3 = b.x * move_input.x + Vector3.UP * move_input.y - b.z * move_input.z
	return dir.normalized() if dir.length_squared() > 0.0001 else Vector3.ZERO


func _update_swim(intent: Vector3, delta: float) -> void:
	var data: CreatureData = _creature.data
	var b: Basis = _creature.global_basis
	var wish: Vector3 = b.x * intent.x + Vector3.UP * intent.y - b.z * intent.z
	if wish.length_squared() > 1.0:
		wish = wish.normalized()
	var v: Vector3 = _creature.velocity
	var max_speed: float = data.max_speed * speed_multiplier
	if wish.length_squared() > 0.0001 and v.length() <= max_speed + 0.01:
		# 추진: 목표 속도로 가속 (방향 전환도 같은 가속도로)
		v = v.move_toward(wish * max_speed, data.acceleration * delta)
	else:
		# 관성 + 물 저항: 손 뗐거나 대시 직후 최고속도를 넘었을 때 지수 감속
		v *= exp(-data.water_drag * delta)
		if v.length() < stop_threshold:
			v = Vector3.ZERO
	_creature.velocity = v


func _set_iframes(duration: float) -> void:
	_iframe_timer = duration
	_creature.health.invincible = duration > 0.0
	iframes_changed.emit(_creature.health.invincible)


func _tick_iframes(delta: float) -> void:
	if _iframe_timer <= 0.0:
		return
	_iframe_timer -= delta
	if _iframe_timer <= 0.0:
		_iframe_timer = 0.0
		_creature.health.invincible = false
		iframes_changed.emit(false)


func _is_alive() -> bool:
	return _creature != null and not _creature.is_dead()


func get_look_forward() -> Vector3:
	return -Basis.from_euler(Vector3(target_pitch, target_yaw, 0.0)).z
