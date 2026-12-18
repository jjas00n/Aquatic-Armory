@abstract
class_name WeaponBase
extends Node3D
## 모든 무기의 부모 = WeaponMove 실행기.
##   하위 클래스: 입력 → 어떤 동작을 낼지(콤보 규칙)만 정하고 start_move(move)를 부른다.
##   여기서: 스태미나 소모, 애니메이션 재생(히트박스 on/off·몸 비틀기·궤적은 AnimationPlayer 트랙),
##           돌진/후퇴 이동, 무적 구간, 피해 계산(속도 보너스), 타격감(히트스톱·카메라·파티클).
## 컨트롤러: try_attack() / try_special() / try_back()을 입력 버퍼가 살아 있는 동안 매 프레임 호출.
##   is_busy() 동안은 이동 입력을 막고, 회피는 can_dodge_cancel()일 때만 cancel() 후 허용.
## 애니메이션: 무기 씬에 "move_<키>" 애니메이션이 이미 있으면 그걸 쓰고, 없으면 WeaponMove로 자동 생성.

signal attacked
signal special_used
signal move_started(move: WeaponMove)
signal move_finished(move: WeaponMove)
## 무기 히트박스가 대상을 맞힘 (실제 들어간 피해)
signal hit_landed(hurtbox: Hurtbox, damage_dealt: float)
## 카메라 연출 요청 (흔들림 세기 m, FOV 추가 도) — 컨트롤러가 카메라에 연결
signal camera_kick(shake: float, fov_add: float)

@export var attack_cooldown: float = 0.0
@export var special_cooldown: float = 0.0
## 기본 공격 피해 배율 (WeaponMove를 안 쓰는 단순 무기용)
@export var attack_multiplier: float = 1.0
@export var special_multiplier: float = 1.5
## 히트스톱 사용 (테스트에서 끄기)
@export var hit_stop_enabled: bool = true

var creature: Creature
## 록온 지점 등 "노리는 곳"을 돌려주는 함수 (Vector3 또는 null). 컨트롤러가 설정.
var focus_getter: Callable

var current_move: WeaponMove
## 현재 동작 시작 후 경과 (초)
var move_time: float = 0.0

var _attack_timer: float = 0.0
var _special_timer: float = 0.0
var _move_dir: Vector3 = Vector3.ZERO
var _iframes_given: bool = false
var _motion_done: bool = false
var _anim: AnimationPlayer
var _anim_names: Dictionary[WeaponMove, StringName] = {}
var _hitboxes: Array[Hitbox] = []


func setup(owner_creature: Creature) -> void:
	creature = owner_creature
	_anim = get_node_or_null(^"AnimationPlayer") as AnimationPlayer
	if _anim == null:
		_anim = AnimationPlayer.new()
		_anim.name = &"AnimationPlayer"
		add_child(_anim)
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	_collect_hitboxes(self)
	for move_key: StringName in get_moves().keys():
		_register_move(move_key, get_moves()[move_key])
	creature.teleported.connect(cancel)
	creature.died.connect(func(_c: Creature) -> void: cancel())


## 하위 클래스: 이 무기의 동작 목록 {키: WeaponMove}. 애니메이션 이름 = "move_<키>".
func get_moves() -> Dictionary[StringName, WeaponMove]:
	return {}


func _physics_process(delta: float) -> void:
	_attack_timer = maxf(0.0, _attack_timer - delta)
	_special_timer = maxf(0.0, _special_timer - delta)
	if current_move != null:
		_update_move(delta)


# --- 입력 진입점 -------------------------------------------------------------------

func can_attack() -> bool:
	return _attack_timer <= 0.0 and _is_owner_free()


func can_special() -> bool:
	return _special_timer <= 0.0 and _is_owner_free()


func try_attack() -> bool:
	if not can_attack():
		return false
	_attack_timer = attack_cooldown
	_perform_attack()
	attacked.emit()
	return true


func try_special() -> bool:
	if not can_special():
		return false
	_special_timer = special_cooldown
	_perform_special()
	special_used.emit()
	return true


## 뒤(S) 입력. 무기 전용 동작이 없으면 false → 컨트롤러가 후진 수영으로 쓴다.
func try_back() -> bool:
	return false


func is_busy() -> bool:
	return current_move != null


func can_dodge_cancel() -> bool:
	if current_move == null:
		return true
	return current_move.dodge_cancel_start >= 0.0 and move_time >= current_move.dodge_cancel_start


## 동작 즉시 중단 (회피 캔슬, 순간이동, 사망).
func cancel() -> void:
	if current_move == null:
		return
	var move: WeaponMove = current_move
	_end_move()
	move_finished.emit(move)


## 남은 쿨다운 비율 (0 = 사용 가능, 1 = 방금 사용). HUD용.
func get_attack_cooldown_ratio() -> float:
	return _attack_timer / attack_cooldown if attack_cooldown > 0.0 else 0.0


func get_special_cooldown_ratio() -> float:
	return _special_timer / special_cooldown if special_cooldown > 0.0 else 0.0


func get_damage(multiplier: float) -> float:
	if creature == null:
		return 0.0
	return creature.get_attack_power() * multiplier


## 노리는 지점 (록온 등). 없으면 null.
func get_focus_position() -> Variant:
	if focus_getter.is_valid():
		return focus_getter.call()
	return null


func has_stamina_for(move: WeaponMove) -> bool:
	return move != null and creature.stamina.has(move.stamina_cost)


# --- 동작 실행 ---------------------------------------------------------------------

## 동작 시작 (스태미나가 모자라면 false). 진행 중인 동작은 끊는다.
func start_move(move: WeaponMove) -> bool:
	if move == null or not creature.stamina.try_consume(move.stamina_cost):
		return false
	if current_move != null:
		_end_move()
	current_move = move
	move_time = 0.0
	_iframes_given = false
	_motion_done = not move.has_motion()
	creature.motor.stop_dash()
	_move_dir = _get_move_direction(move)
	_arm_hitbox(move)
	creature.model.rotation.y = 0.0
	_anim.stop()
	_anim.play(_anim_names[move])
	if move.has_motion():
		creature.motor.set_external_velocity(Vector3.ZERO)
	if move.fov_kick > 0.0:
		camera_kick.emit(0.0, move.fov_kick)
	if move.start_splash:
		HitBurst.spawn(_fx_parent(), creature.global_position, Color(0.8, 0.95, 1.0, 0.8), 28, 5.0)
	move_started.emit(move)
	return true


func _update_move(delta: float) -> void:
	var move: WeaponMove = current_move
	var t0: float = move_time
	move_time += delta
	if not _iframes_given and move.iframes_start >= 0.0 and move_time >= move.iframes_start:
		_iframes_given = true
		creature.motor.grant_iframes(maxf(0.0, move.iframes_end - maxf(move.iframes_start, t0)))
	if not _motion_done:
		if move_time >= move.move_time:
			_motion_done = true
			creature.motor.clear_external_velocity(_move_dir * move.move_exit_speed)
			if move.end_splash:
				HitBurst.spawn(_fx_parent(), creature.global_position, Color(0.8, 0.95, 1.0, 0.8), 20, 3.0)
		else:
			var u0: float = t0 / move.move_time
			var u1: float = move_time / move.move_time
			var step: float = move.move_distance * (_ease_out(u1, move.move_ease) - _ease_out(u0, move.move_ease))
			creature.motor.set_external_velocity(_move_dir * step / maxf(delta, 0.0001))
	if move_time >= move.duration:
		_end_move()
		_on_move_finished(move)
		move_finished.emit(move)


## 하위 클래스: 동작이 끝까지 재생됐을 때 (콤보 창 열기 등). 캔슬로 끝났을 땐 불리지 않음.
func _on_move_finished(_move: WeaponMove) -> void:
	pass


func _end_move() -> void:
	_anim.stop()
	for hb: Hitbox in _hitboxes:
		hb.active = false
	var trail_node: CPUParticles3D = get_node_or_null(^"Trail") as CPUParticles3D
	if trail_node != null:
		trail_node.emitting = false
	if not _motion_done:
		creature.motor.clear_external_velocity(Vector3.ZERO)
		_motion_done = true
	creature.model.rotation.y = 0.0
	current_move = null


func _get_move_direction(move: WeaponMove) -> Vector3:
	var focus: Variant = get_focus_position()
	var pos: Vector3 = creature.global_position
	match move.direction:
		WeaponMove.Direction.FORWARD:
			if focus is Vector3 and (focus as Vector3).distance_squared_to(pos) > 0.01:
				return pos.direction_to(focus as Vector3)
			return creature.motor.get_look_forward()
		WeaponMove.Direction.BACKWARD:
			if focus is Vector3 and (focus as Vector3).distance_squared_to(pos) > 0.01:
				return (focus as Vector3).direction_to(pos)
			return creature.global_basis.z
	return Vector3.ZERO


func _arm_hitbox(move: WeaponMove) -> void:
	if not move.has_hit():
		return
	var hb: Hitbox = get_node_or_null(move.hitbox_path) as Hitbox
	if hb == null:
		push_error("[WeaponBase] %s: 히트박스 %s 없음" % [move.display_name, move.hitbox_path])
		return
	var speed: float = maxf(creature.velocity.length(), move.get_move_speed())
	var bonus: float = 1.0 + clampf(speed / maxf(1.0, creature.data.dash_speed), 0.0, 1.5) * move.speed_bonus
	hb.damage = get_damage(move.damage_multiplier) * bonus
	hb.stagger = move.stagger
	hb.source = creature


static func _ease_out(u: float, power: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return 1.0 - pow(1.0 - u, power)


# --- 타격감 -------------------------------------------------------------------------

func _on_hitbox_hit(hurtbox: Hurtbox, dealt: float, hitbox: Hitbox) -> void:
	var move: WeaponMove = current_move
	var stop: float = move.hit_stop if move != null else 0.06
	var shake: float = move.hit_shake if move != null else 0.1
	var color: Color = move.hit_burst_color if move != null else Color.WHITE
	var amount: int = move.hit_burst_amount if move != null else 16
	# 맞은 지점 ≈ 히트박스와 허트박스 사이
	var pos: Vector3 = hitbox.global_position.lerp(hurtbox.global_position, 0.5)
	HitBurst.spawn(_fx_parent(), pos, color, amount, 4.0)
	if hit_stop_enabled and stop > 0.0:
		HitStop.apply(get_tree(), stop)
	camera_kick.emit(shake, 0.0)
	hit_landed.emit(hurtbox, dealt)


func _fx_parent() -> Node:
	var scene: Node = get_tree().current_scene
	return scene if scene != null else get_tree().root


# --- 초기화 ------------------------------------------------------------------------

func _collect_hitboxes(node: Node) -> void:
	for child: Node in node.get_children():
		var hb: Hitbox = child as Hitbox
		if hb != null:
			hb.source = creature
			hb.active = false
			hb.hit.connect(_on_hitbox_hit.bind(hb))
			_hitboxes.append(hb)
		_collect_hitboxes(child)


func _register_move(key: StringName, move: WeaponMove) -> void:
	if move == null:
		return
	var anim_name: StringName = StringName("move_%s" % key)
	_anim_names[move] = anim_name
	if _anim.has_animation(anim_name):
		return
	var lib: AnimationLibrary
	if _anim.has_animation_library(&""):
		lib = _anim.get_animation_library(&"")
	else:
		lib = AnimationLibrary.new()
		_anim.add_animation_library(&"", lib)
	lib.add_animation(anim_name, _build_animation(move))


## WeaponMove 타이밍 → 히트박스 / 몸 비틀기·스핀 / 궤적 트랙.
func _build_animation(move: WeaponMove) -> Animation:
	var root: Node = _anim.get_node(_anim.root_node)
	var a: Animation = Animation.new()
	a.length = move.duration
	if move.has_hit():
		var hb: Node = get_node_or_null(move.hitbox_path)
		if hb != null:
			var tr: int = a.add_track(Animation.TYPE_VALUE)
			a.track_set_path(tr, NodePath("%s:active" % root.get_path_to(hb)))
			a.value_track_set_update_mode(tr, Animation.UPDATE_DISCRETE)
			a.track_insert_key(tr, 0.0, false)
			a.track_insert_key(tr, move.active_start, true)
			a.track_insert_key(tr, move.active_end, false)
	# 몸 비틀기 / 스핀 (Model은 무기의 조상 → 상대 경로)
	var rot: int = a.add_track(Animation.TYPE_VALUE)
	a.track_set_path(rot, NodePath("%s:rotation:y" % root.get_path_to(creature.model)))
	a.track_set_interpolation_type(rot, Animation.INTERPOLATION_LINEAR)
	a.track_insert_key(rot, 0.0, 0.0)
	if move.spin_turns != 0.0 and move.move_time > 0.0:
		a.track_insert_key(rot, move.move_time, TAU * move.spin_turns)
	elif move.swing_from_deg != 0.0 or move.swing_to_deg != 0.0:
		var hit_start: float = move.active_start if move.has_hit() else move.duration * 0.25
		var hit_end: float = move.active_end if move.has_hit() else move.duration * 0.5
		a.track_insert_key(rot, hit_start, deg_to_rad(move.swing_from_deg))
		a.track_insert_key(rot, hit_end, deg_to_rad(move.swing_to_deg))
		a.track_insert_key(rot, move.duration, 0.0)
	var trail_node: Node = get_node_or_null(^"Trail")
	if trail_node != null:
		var tt: int = a.add_track(Animation.TYPE_VALUE)
		a.track_set_path(tt, NodePath("%s:emitting" % root.get_path_to(trail_node)))
		a.value_track_set_update_mode(tt, Animation.UPDATE_DISCRETE)
		a.track_insert_key(tt, 0.0, move.trail)
		if move.trail:
			a.track_insert_key(tt, maxf(0.01, move.move_time), false)
	return a


func _is_owner_alive() -> bool:
	return creature != null and not creature.is_dead()


## 살아 있고 회피·경직·회복 시전 중이 아님 (동작을 새로 시작할 수 있는 몸 상태)
func _is_owner_free() -> bool:
	return (_is_owner_alive() and not creature.motor.is_dodging() and not creature.motor.is_stunned()
		and not creature.heal.is_casting())


@abstract func _perform_attack() -> void
@abstract func _perform_special() -> void
