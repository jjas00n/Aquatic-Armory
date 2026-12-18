class_name Boss
extends CharacterBody3D
## 보스 베이스: 상태머신 + 페이즈 + 경직(그로기).
##   IDLE → (패턴 선택) → TELEGRAPH → ATTACK → RECOVERY → IDLE …
##   경직 게이지가 차면 어느 상태든 끊고 GROGGY (추가 피해) → IDLE
##   체력 비율이 phase_thresholds 아래로 내려가면 phase_changed
## 패턴은 BossAttack 리소스. 히트박스 on/off·미리보기는 AnimationPlayer 트랙으로 (없으면 타이밍으로 자동 생성).
## 여러 번 치는 패턴은 BossAttack.active_windows, 이어지는 패턴은 follow_up.
## 투사체처럼 코드가 필요한 패턴은 리그를 BossAttackRig로 — 상태 바뀔 때 훅이 불린다.
##
## 보스 씬 구성 (이름 고정, unique):
##   %HealthComponent, %BodyMesh (발광·피격 플래시), %Attacks/<rig_name>/{Hitbox, Preview}, %AnimationPlayer
##   Hurtbox(레이어 6)는 어디든 자손으로 — 약점은 damage_multiplier·is_weakpoint
##   LockOnPoint는 록온 부위

signal state_changed(new_state: State, old_state: State)
signal phase_changed(phase: int)
signal attack_started(attack: BossAttack)
signal stagger_changed(current: float, maximum: float)
signal groggy_started
signal groggy_ended
signal damaged(amount: float, weak: bool)
signal died
## reset_fight() 후 (아레나 재시작)
signal fight_reset

enum State { IDLE, TELEGRAPH, ATTACK, RECOVERY, GROGGY, DEAD }

const GROUP_LOCKABLE: StringName = &"lockable"
const GROUP_BOSS: StringName = &"boss"
const GROUP_PLAYER: StringName = &"player"
const LAYER_WORLD: int = 1
const LAYER_BOSS: int = 3
const LAYER_WEAKPOINT: int = 6

@export var display_name: String = "Boss"
@export var max_health: float = 500.0
## 체력 비율이 이 값들 아래로 떨어질 때마다 다음 페이즈 (큰 값부터, 예: [0.5])
@export var phase_thresholds: PackedFloat32Array = PackedFloat32Array()
@export var attacks: Array[BossAttack] = []

@export_group("Movement")
@export var move_speed: float = 5.0
## 대상 쪽으로 몸 돌리는 속도 (클수록 빠름)
@export var turn_rate: float = 3.0
## IDLE 중 이 거리보다 멀면 다가감
@export var preferred_distance: float = 9.0
@export var idle_time_min: float = 0.6
@export var idle_time_max: float = 1.4
@export var max_pitch_deg: float = 50.0

@export_group("Stagger")
@export var stagger_max: float = 100.0
## 마지막 피격 후 이 시간이 지나면 경직 게이지가 줄어듦
@export var stagger_decay_delay: float = 3.0
@export var stagger_decay_rate: float = 15.0
@export var groggy_time: float = 2.0
## 그로기 중 받는 피해 배율
@export var groggy_damage_multiplier: float = 1.5

@export_group("Feedback")
@export var telegraph_glow: Color = Color(1.0, 0.55, 0.1)
@export var active_glow: Color = Color(1.0, 0.15, 0.1)
@export var groggy_glow: Color = Color(0.45, 0.6, 1.0)
@export var hit_flash_time: float = 0.08
## 0이면 매번 무작위, 아니면 고정 시드 (테스트용)
@export var rng_seed: int = 0

var state: State = State.IDLE
var phase: int = 1
var stagger: float = 0.0
var target: Node3D
var current_attack: BossAttack

var _state_time: float = 0.0
var _idle_wait: float = 1.0
var _cooldowns: Dictionary[BossAttack, float] = {}
var _since_last_hit: float = 999.0
var _flash_timer: float = 0.0
var _last_hurtbox: Hurtbox
var _pending_stagger: float = 0.0
var _yaw: float = 0.0
var _pitch: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _body_material: StandardMaterial3D
var _hurtboxes: Array[Hurtbox] = []
var _spawn_transform: Transform3D
var _recovery_extra: float = 0.0
var _rigs: Array[BossAttackRig] = []
var _death_tween: Tween

@onready var health: HealthComponent = %HealthComponent
@onready var body_mesh: MeshInstance3D = %BodyMesh
@onready var attacks_root: Node3D = %Attacks
@onready var anim: AnimationPlayer = %AnimationPlayer


func _ready() -> void:
	add_to_group(GROUP_LOCKABLE)
	add_to_group(GROUP_BOSS)
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = 0
	collision_mask = 0
	set_collision_layer_value(LAYER_BOSS, true)
	set_collision_mask_value(LAYER_WORLD, true)  # 플레이어는 통과 (돌진이 플레이어를 관통 → 회피 판정이 공정)
	if rng_seed != 0:
		_rng.seed = rng_seed
	else:
		_rng.randomize()
	_spawn_transform = global_transform
	_sync_angles()

	health.setup(max_health)
	health.damaged.connect(_on_health_damaged)
	health.died.connect(_on_health_died)
	_collect_hurtboxes(self)
	_setup_rigs()
	_setup_material()
	_build_animations()
	_enter_idle()


# --- 조회 -----------------------------------------------------------------------

func is_dead() -> bool:
	return state == State.DEAD


func get_state_name() -> String:
	return State.keys()[state]


func get_hurtboxes() -> Array[Hurtbox]:
	return _hurtboxes


func get_rig(attack: BossAttack) -> Node3D:
	return attacks_root.get_node_or_null(NodePath(attack.rig_name)) as Node3D


func get_hitbox(attack: BossAttack) -> Hitbox:
	var rig: Node3D = get_rig(attack)
	return rig.get_node_or_null(^"Hitbox") as Hitbox if rig != null else null


func get_preview(attack: BossAttack) -> Node3D:
	var rig: Node3D = get_rig(attack)
	return rig.get_node_or_null(^"Preview") as Node3D if rig != null else null


func get_animation_name(attack: BossAttack) -> StringName:
	if attack.animation_name != &"":
		return attack.animation_name
	return StringName("attack_%s" % attack.rig_name)


# --- 상태머신 ---------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	target = _find_target()
	_state_time += delta
	_tick_cooldowns(delta)
	_tick_stagger(delta)
	_flash_timer = maxf(0.0, _flash_timer - delta)

	match state:
		State.IDLE:
			_update_idle(delta)
		State.TELEGRAPH:
			velocity = velocity.move_toward(Vector3.ZERO, move_speed * 4.0 * delta)
			if current_attack.track_target_during_telegraph:
				_face_target(delta, turn_rate * 1.5)
			_rig_update(delta)
			if _state_time >= current_attack.telegraph_time:
				_set_state(State.ATTACK)
				_rig_call(&"on_active")
		State.ATTACK:
			var lunging: bool = current_attack.lunge_speed > 0.0 and current_attack.is_in_window(_state_time)
			velocity = get_forward() * current_attack.lunge_speed if lunging else Vector3.ZERO
			_rig_update(delta)
			if current_attack != null and _state_time >= current_attack.get_active_end():
				_set_state(State.RECOVERY)
				_rig_call(&"on_recovery")
		State.RECOVERY:
			velocity = velocity.move_toward(Vector3.ZERO, move_speed * 4.0 * delta)
			_rig_update(delta)
			if current_attack != null and _state_time >= current_attack.recovery_time + _recovery_extra:
				var next: BossAttack = current_attack.follow_up
				if next != null and target != null:
					_start_attack(next)
				else:
					_enter_idle()
		State.GROGGY:
			velocity = velocity.move_toward(Vector3.ZERO, move_speed * 4.0 * delta)
			if _state_time >= groggy_time:
				_end_groggy()
	move_and_slide()
	_update_glow()


func get_forward() -> Vector3:
	return -global_basis.z


func _update_idle(delta: float) -> void:
	if target == null:
		velocity = velocity.move_toward(Vector3.ZERO, move_speed * 4.0 * delta)
		return
	_face_target(delta, turn_rate)
	var to_target: Vector3 = target.global_position - global_position
	var dist: float = to_target.length()
	if dist > preferred_distance:
		velocity = velocity.move_toward(to_target.normalized() * move_speed, move_speed * 3.0 * delta)
	else:
		velocity = velocity.move_toward(Vector3.ZERO, move_speed * 3.0 * delta)
	if _state_time >= _idle_wait:
		var attack: BossAttack = _choose_attack(dist, get_target_angle())
		if attack != null:
			_start_attack(attack)
		else:
			_idle_wait = _state_time + 0.2  # 쓸 수 있는 패턴이 없으면 조금 더 다가가며 재시도


## 대상이 정면에서 몇 도 옆에 있나 (수평, 0~180). 대상 없으면 0.
func get_target_angle() -> float:
	if target == null:
		return 0.0
	var to: Vector3 = (target.global_position - global_position) * Vector3(1, 0, 1)
	var fwd: Vector3 = get_forward() * Vector3(1, 0, 1)
	if to.length_squared() < 0.0001 or fwd.length_squared() < 0.0001:
		return 0.0
	return rad_to_deg(fwd.angle_to(to))


func _choose_attack(dist: float, angle_deg: float = 0.0) -> BossAttack:
	var total: float = 0.0
	var candidates: Array[BossAttack] = []
	for attack: BossAttack in attacks:
		if attack.is_usable(dist, phase, angle_deg) and _cooldowns.get(attack, 0.0) <= 0.0:
			candidates.append(attack)
			total += attack.weight
	if candidates.is_empty():
		return null
	var roll: float = _rng.randf() * total
	for attack: BossAttack in candidates:
		roll -= attack.weight
		if roll <= 0.0:
			return attack
	return candidates.back()


func _start_attack(attack: BossAttack) -> void:
	current_attack = attack
	_recovery_extra = 0.0
	_cooldowns[attack] = attack.cooldown
	# 리그를 여러 패턴이 같이 쓸 수 있으니 (작살 던지기/뽑기) 시작할 때 이 패턴 값으로
	var hitbox: Hitbox = get_hitbox(attack)
	if hitbox != null:
		hitbox.damage = attack.damage
		hitbox.stagger = attack.stagger
	var anim_name: StringName = get_animation_name(attack)
	anim.stop()
	anim.play(anim_name)
	_set_state(State.TELEGRAPH)
	_rig_call(&"on_telegraph")
	attack_started.emit(attack)


## 현재 패턴의 후딜을 늘림 (작살이 바위에 꽂혀 뽑기 실패 등 — 리그가 부름)
func extend_recovery(extra: float) -> void:
	_recovery_extra += maxf(0.0, extra)


## 상태 경과 시간 (리그·테스트용)
func get_state_time() -> float:
	return _state_time


func _get_current_rig() -> BossAttackRig:
	return get_rig(current_attack) as BossAttackRig if current_attack != null else null


func _rig_call(method: StringName) -> void:
	var rig: BossAttackRig = _get_current_rig()
	if rig != null:
		rig.call(method, current_attack)


func _rig_update(delta: float) -> void:
	var rig: BossAttackRig = _get_current_rig()
	if rig != null:
		rig.on_update(current_attack, state, _state_time, delta)


func _enter_idle() -> void:
	current_attack = null
	_idle_wait = _rng.randf_range(idle_time_min, idle_time_max)
	_set_state(State.IDLE)


func _set_state(new_state: State) -> void:
	var old: State = state
	state = new_state
	_state_time = 0.0
	if new_state != old:
		state_changed.emit(new_state, old)


func _face_target(delta: float, rate: float) -> void:
	if target == null:
		return
	var d: Vector3 = target.global_position - global_position
	if d.length_squared() < 0.01:
		return
	d = d.normalized()
	var w: float = 1.0 - exp(-rate * delta)
	var max_pitch: float = deg_to_rad(max_pitch_deg)
	_yaw = lerp_angle(_yaw, atan2(-d.x, -d.z), w)
	_pitch = lerpf(_pitch, clampf(asin(d.y), -max_pitch, max_pitch), w)
	global_basis = Basis.from_euler(Vector3(_pitch, _yaw, 0.0))


func _find_target() -> Node3D:
	var node: Node3D = get_tree().get_first_node_in_group(GROUP_PLAYER) as Node3D
	if node == null or not is_instance_valid(node):
		return null
	var c: Creature = node as Creature
	if c != null and c.is_dead():
		return null
	return node


func _tick_cooldowns(delta: float) -> void:
	for attack: BossAttack in _cooldowns.keys():
		_cooldowns[attack] = maxf(0.0, _cooldowns[attack] - delta)


# --- 경직 / 그로기 -----------------------------------------------------------------

func _tick_stagger(delta: float) -> void:
	_since_last_hit += delta
	if state == State.GROGGY or stagger <= 0.0 or _since_last_hit < stagger_decay_delay:
		return
	stagger = maxf(0.0, stagger - stagger_decay_rate * delta)
	stagger_changed.emit(stagger, stagger_max)


func add_stagger(amount: float) -> void:
	if state == State.GROGGY or state == State.DEAD or amount <= 0.0:
		return
	stagger = minf(stagger_max, stagger + amount)
	stagger_changed.emit(stagger, stagger_max)
	if stagger >= stagger_max:
		_start_groggy()


func _start_groggy() -> void:
	_interrupt_attack()
	health.damage_multiplier = groggy_damage_multiplier
	_set_state(State.GROGGY)
	groggy_started.emit()


func _end_groggy() -> void:
	health.damage_multiplier = 1.0
	stagger = 0.0
	stagger_changed.emit(stagger, stagger_max)
	groggy_ended.emit()
	_enter_idle()


func _interrupt_attack() -> void:
	anim.stop()
	for attack: BossAttack in _all_attacks():
		var hitbox: Hitbox = get_hitbox(attack)
		if hitbox != null:
			hitbox.active = false
		var preview: Node3D = get_preview(attack)
		if preview != null:
			preview.visible = false
	for rig: BossAttackRig in _rigs:
		rig.on_interrupt()
	current_attack = null


# --- 피격 -------------------------------------------------------------------------

## Hurtbox는 체력을 깎기 "전에" 이 시그널을 보낸다 → 경직은 체력 피해 뒤에 반영
## (안 그러면 그로기를 일으킨 그 공격까지 그로기 추가 피해를 받음)
func _on_hurtbox_hit(damage: float, _source: Node, stagger_amount: float, hurtbox: Hurtbox) -> void:
	_last_hurtbox = hurtbox
	_since_last_hit = 0.0
	var amount: float = stagger_amount * hurtbox.stagger_multiplier
	if damage * hurtbox.damage_multiplier > 0.0:
		_pending_stagger += amount
	else:
		add_stagger(amount)


func _on_health_damaged(amount: float, _source: Node) -> void:
	var weak: bool = _last_hurtbox != null and _last_hurtbox.is_weakpoint
	var pos: Vector3 = (_last_hurtbox.global_position if _last_hurtbox != null else global_position) + Vector3.UP * 1.5
	DamageNumber.spawn(get_parent() if get_parent() != null else self, pos, amount, weak)
	_flash_timer = hit_flash_time
	damaged.emit(amount, weak)
	_last_hurtbox = null
	_check_phase()
	if _pending_stagger > 0.0 and not health.is_dead():
		var pending: float = _pending_stagger
		_pending_stagger = 0.0
		add_stagger(pending)
	_pending_stagger = 0.0


func _check_phase() -> void:
	var ratio: float = health.get_ratio()
	while phase - 1 < phase_thresholds.size() and ratio <= phase_thresholds[phase - 1] and not health.is_dead():
		phase += 1
		phase_changed.emit(phase)


func _on_health_died() -> void:
	_interrupt_attack()
	health.damage_multiplier = 1.0
	velocity = Vector3.ZERO
	remove_from_group(GROUP_LOCKABLE)
	_set_state(State.DEAD)
	_update_glow()
	died.emit()
	# 임시 사망 연출: 천천히 가라앉으며 기울어짐 (아트 패스에서 교체)
	_death_tween = create_tween().set_parallel(true)
	_death_tween.tween_property(self, "position:y", position.y - 3.0, 2.5).set_ease(Tween.EASE_IN)
	_death_tween.tween_property(self, "rotation:z", 1.2, 2.5)


## 아레나 재시작: 처음 자리·체력·페이즈·경직으로 되돌림 (씬 리로드 없이).
func reset_fight() -> void:
	if _death_tween != null:
		_death_tween.kill()
		_death_tween = null
	_interrupt_attack()
	global_transform = _spawn_transform
	velocity = Vector3.ZERO
	_sync_angles()
	health.damage_multiplier = 1.0
	health.setup(max_health)
	phase = 1
	stagger = 0.0
	_pending_stagger = 0.0
	_since_last_hit = 999.0
	_flash_timer = 0.0
	_last_hurtbox = null
	_cooldowns.clear()
	_recovery_extra = 0.0
	for rig: BossAttackRig in _rigs:
		rig.on_reset()
	if not is_in_group(GROUP_LOCKABLE):
		add_to_group(GROUP_LOCKABLE)
	stagger_changed.emit(stagger, stagger_max)
	_enter_idle()
	_update_glow()
	fight_reset.emit()


func _sync_angles() -> void:
	var euler: Vector3 = global_basis.get_euler()
	_yaw = euler.y
	_pitch = euler.x


# --- 초기화 -------------------------------------------------------------------------

func _collect_hurtboxes(node: Node) -> void:
	for child: Node in node.get_children():
		var hb: Hurtbox = child as Hurtbox
		if hb != null:
			hb.health = health
			hb.set_layer(LAYER_WEAKPOINT)
			hb.hit_received.connect(_on_hurtbox_hit.bind(hb))
			_hurtboxes.append(hb)
		_collect_hurtboxes(child)


func _setup_rigs() -> void:
	for child: Node in attacks_root.get_children():
		var code_rig: BossAttackRig = child as BossAttackRig
		if code_rig != null:
			code_rig.setup(self)
			_rigs.append(code_rig)
	for attack: BossAttack in _all_attacks():
		var rig: Node3D = get_rig(attack)
		if rig == null:
			push_error("[Boss] %s: Attacks/%s 노드가 없음" % [display_name, attack.rig_name])
			continue
		var hitbox: Hitbox = get_hitbox(attack)
		if hitbox != null:
			hitbox.source = self
			hitbox.damage = attack.damage
			hitbox.stagger = attack.stagger
			hitbox.active = false
		var preview: Node3D = get_preview(attack)
		if preview != null:
			preview.visible = false


func _setup_material() -> void:
	var base: Material = body_mesh.get_active_material(0)
	_body_material = (base.duplicate() as StandardMaterial3D) if base is StandardMaterial3D else StandardMaterial3D.new()
	body_mesh.material_override = _body_material


## BossAttack 타이밍으로 히트박스·미리보기 트랙을 가진 애니메이션 생성 (손으로 만든 게 있으면 그걸 사용).
func _build_animations() -> void:
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	var lib: AnimationLibrary
	if anim.has_animation_library(&""):
		lib = anim.get_animation_library(&"")
	else:
		lib = AnimationLibrary.new()
		anim.add_animation_library(&"", lib)
	var root: Node = anim.get_node(anim.root_node)
	for attack: BossAttack in _all_attacks():
		var anim_name: StringName = get_animation_name(attack)
		if anim.has_animation(anim_name):
			continue
		var a: Animation = Animation.new()
		a.length = attack.get_total_time()
		var t0: float = attack.telegraph_time
		var hitbox: Hitbox = get_hitbox(attack)
		if hitbox != null:
			var tr: int = a.add_track(Animation.TYPE_VALUE)
			a.track_set_path(tr, NodePath("%s:active" % root.get_path_to(hitbox)))
			a.value_track_set_update_mode(tr, Animation.UPDATE_DISCRETE)
			a.track_insert_key(tr, 0.0, false)
			var windows: PackedVector3Array = attack.get_windows()
			# 타마다 피해 배율이 다르면 damage 트랙도 (예: 3연찌르기 마지막 타가 강함)
			var dmg_tr: int = -1
			for w: Vector3 in windows:
				if not is_equal_approx(w.z, 1.0):
					dmg_tr = a.add_track(Animation.TYPE_VALUE)
					a.track_set_path(dmg_tr, NodePath("%s:damage" % root.get_path_to(hitbox)))
					a.value_track_set_update_mode(dmg_tr, Animation.UPDATE_DISCRETE)
					break
			for w: Vector3 in windows:
				a.track_insert_key(tr, t0 + w.x, true)
				a.track_insert_key(tr, t0 + w.y, false)
				if dmg_tr >= 0:
					a.track_insert_key(dmg_tr, maxf(0.0, t0 + w.x - 0.001), attack.damage * w.z)
		var preview: Node3D = get_preview(attack)
		if preview != null:
			var tr2: int = a.add_track(Animation.TYPE_VALUE)
			a.track_set_path(tr2, NodePath("%s:visible" % root.get_path_to(preview)))
			a.value_track_set_update_mode(tr2, Animation.UPDATE_DISCRETE)
			a.track_insert_key(tr2, 0.0, true)
			a.track_insert_key(tr2, t0, false)
		lib.add_animation(anim_name, a)


## 패턴 목록 + follow_up으로만 나오는 패턴 (중복 없이)
func _all_attacks() -> Array[BossAttack]:
	var out: Array[BossAttack] = []
	var queue: Array[BossAttack] = attacks.duplicate()
	while not queue.is_empty():
		var a: BossAttack = queue.pop_front()
		if a == null or out.has(a):
			continue
		out.append(a)
		if a.follow_up != null:
			queue.append(a.follow_up)
	return out


# --- 발광 -------------------------------------------------------------------------

func _update_glow() -> void:
	var col: Color = Color.BLACK
	var energy: float = 0.0
	match state:
		State.TELEGRAPH:
			# 예고: 점점 밝아지며 깜빡임
			var t: float = clampf(_state_time / maxf(0.01, current_attack.telegraph_time), 0.0, 1.0)
			col = telegraph_glow
			energy = (0.6 + 1.8 * t) * (0.75 + 0.25 * sin(_state_time * 30.0))
		State.ATTACK:
			col = active_glow
			energy = 2.5
		State.GROGGY:
			col = groggy_glow
			energy = 1.2 + 0.6 * sin(_state_time * 8.0)
	if _flash_timer > 0.0:
		col = Color.WHITE
		energy = 3.0
	_body_material.emission_enabled = energy > 0.0
	_body_material.emission = col
	_body_material.emission_energy_multiplier = energy
