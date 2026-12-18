class_name HarpoonRig
extends BossAttackRig
## 줄 달린 작살 (작살 던지기 + 작살 뽑기가 같이 쓰는 리그, Attacks/Harpoon).
##   던지기: 예고 동안 어깨 위로 들고 손에서 플레이어로 붉은 조준선 → 공격 시작에 조준선 방향으로 발사.
##           바위(cover 그룹)·바닥·벽에 닿거나 max_range에서 멈춤. 날아가는 동안만 판정.
##   뽑기:   예고 동안 줄이 팽팽해짐 → 작살이 보스 손으로 되돌아옴. 돌아오는 경로에서 다시 판정 (뒤에서 날아옴).
##           바위에 꽂혔으면 stuck_bonus_enabled일 때 뽑기 실패: 줄을 당기며 버둥댐 → 후딜 + stuck_struggle_time (큰 틈),
##           그 뒤 작살이 빠져 판정 없이 돌아옴.
## 히트박스 on/off는 Boss가 만든 애니메이션 트랙 (던지기 공격 구간 / 뽑기 공격 구간)이고,
## 여기선 작살이 멈춰 있을 때 Hitbox.suppressed로 판정만 막는다.

enum HarpoonState { HELD, FLYING, LANDED, STUCK, STRUGGLE, RETURNING }

const GROUP_COVER: StringName = &"cover"
const LAYER_WORLD: int = 1

@export var throw_attack: BossAttack
@export var pull_attack: BossAttack
@export var throw_speed: float = 35.0
@export var max_range: float = 30.0
@export var return_speed: float = 30.0
## 바위에 꽂힌 작살 뽑기 실패 = 큰 틈 (DESIGN [결정 필요] — 끄면 바위에 꽂혀도 그냥 뽑아 옴)
@export var stuck_bonus_enabled: bool = true
@export var stuck_struggle_time: float = 2.0
## 들고 있는 작살 메시 (던지면 숨김)
@export var held_harpoon: Node3D
## 예고 때 작살을 들어 올리는 위치 (held_harpoon 로컬 기준 오프셋)
@export var raise_offset: Vector3 = Vector3(0.25, 0.6, 0.5)

var harpoon_state: HarpoonState = HarpoonState.HELD

var _dir: Vector3 = Vector3.FORWARD
var _traveled: float = 0.0
var _harmless_return: bool = false
var _struggle_left: float = 0.0
var _held_rest: Vector3
var _rope_material: StandardMaterial3D

@onready var hand: Marker3D = $Hand
@onready var hitbox: Hitbox = $Hitbox
@onready var aim_line: MeshInstance3D = $Hand/AimLine
@onready var rope: MeshInstance3D = $Rope


func _ready() -> void:
	hitbox.top_level = true
	rope.top_level = true
	aim_line.visible = false
	_rope_material = (rope.get_active_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
	rope.material_override = _rope_material
	if held_harpoon != null:
		_held_rest = held_harpoon.position
	_to_hand()


func is_stuck() -> bool:
	return harpoon_state == HarpoonState.STUCK or harpoon_state == HarpoonState.STRUGGLE


func get_harpoon_position() -> Vector3:
	return hitbox.global_position


# --- Boss 훅 ------------------------------------------------------------------------

func on_telegraph(attack: BossAttack) -> void:
	if attack == throw_attack:
		hand.basis = Basis.IDENTITY
		aim_line.visible = true
	elif attack == pull_attack:
		_set_rope_taut(true)


func on_active(attack: BossAttack) -> void:
	if attack == throw_attack:
		aim_line.visible = false
		_launch()
	elif attack == pull_attack:
		_set_rope_taut(false)
		if harpoon_state == HarpoonState.HELD:
			return
		if is_stuck() and stuck_bonus_enabled:
			harpoon_state = HarpoonState.STRUGGLE
			_struggle_left = stuck_struggle_time
			boss.extend_recovery(stuck_struggle_time)
		else:
			_start_return(false)


func on_update(attack: BossAttack, state: int, t: float, _delta: float) -> void:
	if attack != throw_attack or state != Boss.State.TELEGRAPH:
		return
	# 조준: 손에서 대상 쪽으로 (조준선 = 실제 발사 방향, 예고 끝까지 추적)
	if boss.target != null:
		var to_target: Vector3 = boss.target.global_position - hand.global_position
		if to_target.length_squared() > 0.01:
			var up: Vector3 = Vector3.UP if absf(to_target.normalized().y) < 0.98 else Vector3.RIGHT
			hand.global_basis = Basis.looking_at(to_target, up)
	# 작살을 어깨 위로 들어 올림
	if held_harpoon != null:
		var k: float = clampf(t / maxf(0.01, attack.telegraph_time * 0.6), 0.0, 1.0)
		held_harpoon.position = _held_rest + raise_offset * k


func on_interrupt() -> void:
	aim_line.visible = false
	hand.basis = Basis.IDENTITY
	_set_rope_taut(false)
	_to_hand()


# --- 작살 움직임 ---------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	match harpoon_state:
		HarpoonState.FLYING:
			_fly(delta)
		HarpoonState.STRUGGLE:
			_struggle_left -= delta
			# 줄을 잡아당기며 버둥: 작살이 바위에서 떨림
			hitbox.global_position += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.03
			if _struggle_left <= 0.0:
				_start_return(true)
		HarpoonState.RETURNING:
			_return(delta)
	if harpoon_state != HarpoonState.HELD:
		_update_rope()


func _launch() -> void:
	_dir = -hand.global_basis.z
	hitbox.global_position = hand.global_position
	_orient(_dir)
	hitbox.visible = true
	hitbox.suppressed = false
	rope.visible = true
	if held_harpoon != null:
		held_harpoon.visible = false
		held_harpoon.position = _held_rest
	_traveled = 0.0
	harpoon_state = HarpoonState.FLYING


func _fly(delta: float) -> void:
	var step: float = minf(throw_speed * delta, max_range - _traveled)
	var from: Vector3 = hitbox.global_position
	var to: Vector3 = from + _dir * step
	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, 1 << (LAYER_WORLD - 1))
	var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	if not hit.is_empty():
		hitbox.global_position = hit["position"] as Vector3
		var collider: Node = hit["collider"] as Node
		var in_cover: bool = collider != null and collider.is_in_group(GROUP_COVER)
		_land(HarpoonState.STUCK if in_cover else HarpoonState.LANDED)
		return
	hitbox.global_position = to
	_traveled += step
	if _traveled >= max_range - 0.001:
		_land(HarpoonState.LANDED)


func _land(new_state: HarpoonState) -> void:
	harpoon_state = new_state
	hitbox.suppressed = true


func _start_return(harmless: bool) -> void:
	_harmless_return = harmless
	hitbox.suppressed = harmless
	harpoon_state = HarpoonState.RETURNING


func _return(delta: float) -> void:
	var target: Vector3 = hand.global_position
	var to_hand: Vector3 = target - hitbox.global_position
	var dist: float = to_hand.length()
	var step: float = return_speed * delta
	if dist <= step + 0.3:
		_to_hand()
		return
	var d: Vector3 = to_hand / dist
	hitbox.global_position += d * step
	_orient(-d)  # 작살 끝이 보스 반대쪽(날아오는 방향 앞)을 향하게 — 꼬리부터 끌려옴


func _to_hand() -> void:
	harpoon_state = HarpoonState.HELD
	hitbox.suppressed = true
	hitbox.visible = false
	hitbox.global_position = hand.global_position
	rope.visible = false
	_harmless_return = false
	if held_harpoon != null:
		held_harpoon.visible = true
		held_harpoon.position = _held_rest


func _orient(forward: Vector3) -> void:
	if forward.length_squared() < 0.0001:
		return
	var up: Vector3 = Vector3.UP if absf(forward.normalized().y) < 0.98 else Vector3.RIGHT
	hitbox.global_basis = Basis.looking_at(forward, up)


func _update_rope() -> void:
	var a: Vector3 = hand.global_position
	var b: Vector3 = hitbox.global_position
	var length: float = a.distance_to(b)
	if length < 0.05:
		rope.visible = false
		return
	rope.visible = true
	var mid: Vector3 = (a + b) * 0.5
	var dir: Vector3 = (b - a) / length
	var up: Vector3 = Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
	# 로프 메시는 Y축 길이 1 실린더 → Y를 줄 방향으로 눕히고 길이만큼 늘림
	var basis_z: Basis = Basis.looking_at(dir, up)
	var b2: Basis = basis_z * Basis(Vector3.RIGHT, -PI * 0.5)
	rope.global_transform = Transform3D(b2 * Basis.from_scale(Vector3(1.0, length, 1.0)), mid)


func _set_rope_taut(taut: bool) -> void:
	if _rope_material == null:
		return
	_rope_material.emission_enabled = taut
	_rope_material.emission = Color(1.0, 0.35, 0.1)
	_rope_material.emission_energy_multiplier = 2.0 if taut else 0.0
