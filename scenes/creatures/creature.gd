class_name Creature
extends CharacterBody3D
## 모든 생물(플레이어·적 공통)의 공통 몸통.
## 움직임은 PlayerController / AIController가 담당하고, 여기는 데이터·컴포넌트 연결만 한다.
## 정면은 -Z (Godot 기본 forward).

signal died(creature: Creature)
signal damaged(amount: float, source: Node)
## teleport() 후 (컨트롤러·카메라가 시선을 다시 맞추도록)
signal teleported

const LAYER_WORLD: int = 1
const LAYER_PLAYER: int = 2
const LAYER_BOSS: int = 3
const LAYER_PLAYER_HURTBOX: int = 5
const LAYER_BOSS_WEAKPOINT: int = 6

## 회피 무적 동안 몸이 빛나는 색
const IFRAME_GLOW: Color = Color(0.8, 0.95, 1.0)
const IFRAME_ALPHA: float = 0.5

@export var data: CreatureData
## 무적 동안 몸을 반투명하게 (끄면 발광만)
@export var iframe_translucent: bool = true
## true면 player 몸통(2)·player hurtbox(5), false면 boss 몸통(3)·boss weakpoint(6)
@export var is_player: bool = false:
	set(value):
		is_player = value
		if is_inside_tree():
			_setup_collision_layers()

var weapon: WeaponBase = null

@onready var health: HealthComponent = %HealthComponent
@onready var stamina: StaminaComponent = %StaminaComponent
@onready var motor: SwimMotor = %SwimMotor
@onready var hurtbox: Hurtbox = %Hurtbox
@onready var model: Node3D = %Model
@onready var body_shape: CollisionShape3D = %BodyShape
@onready var weapon_mount: Marker3D = %WeaponMount
@onready var graybox_body: MeshInstance3D = %BodyMesh
@onready var graybox_bill: MeshInstance3D = %BillMesh
@onready var dodge_bubbles: CPUParticles3D = %DodgeBubbles
## 1인칭(조준) 카메라 위치
@onready var eye: Marker3D = %Eye

var _body_material: StandardMaterial3D
var _custom_model: Node3D


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_setup_collision_layers()
	if data == null:
		push_error("[Creature] %s: data(CreatureData)가 비어 있음" % name)
		return
	_setup_model()
	hurtbox.health = health
	health.setup(data.max_health)
	stamina.setup(data.max_stamina, data.stamina_regen, data.stamina_regen_delay)
	health.damaged.connect(_on_health_damaged)
	health.died.connect(_on_health_died)
	_spawn_weapon()
	_apply_size()
	motor.setup(self)
	motor.dodge_started.connect(_on_dodge_started)
	motor.dodge_ended.connect(_on_dodge_ended)
	motor.iframes_changed.connect(_on_iframes_changed)


# --- 스탯 조회 --------------------------------------------------------------
# 무기·이동 코드는 data를 직접 읽지 말고 이 함수를 쓴다.
# (추후 보스 처치 보상 = 영구 강화를 GameState에서 여기에 얹을 예정)

func get_size() -> float:
	return data.base_size


func get_attack_power() -> float:
	return data.base_attack


func get_turn_speed() -> float:
	return data.turn_speed


func is_dead() -> bool:
	return health.is_dead()


## 정면 방향 (월드 기준)
func get_forward() -> Vector3:
	return -global_basis.z


## 위치·방향을 즉시 옮기고 이동 상태 초기화 (스폰, 아레나 재시작).
func teleport(xform: Transform3D) -> void:
	global_transform = Transform3D(xform.basis.orthonormalized(), xform.origin)
	velocity = Vector3.ZERO
	motor.sync_to_body()
	teleported.emit()


## 1인칭 조준 중엔 몸 메시를 숨기고 부리(무기)만 보이게.
func set_first_person_view(enabled: bool) -> void:
	if _custom_model != null:
		_custom_model.visible = not enabled
	else:
		graybox_body.visible = not enabled


# --- 내부 ------------------------------------------------------------------

func _setup_collision_layers() -> void:
	collision_layer = 0
	set_collision_layer_value(LAYER_PLAYER if is_player else LAYER_BOSS, true)
	collision_mask = 0
	set_collision_mask_value(LAYER_WORLD, true)
	set_collision_mask_value(LAYER_PLAYER, true)
	set_collision_mask_value(LAYER_BOSS, true)
	if hurtbox != null:
		hurtbox.set_layer(LAYER_PLAYER_HURTBOX if is_player else LAYER_BOSS_WEAKPOINT)


func _setup_model() -> void:
	if data.model_scene != null:
		graybox_body.visible = false
		graybox_bill.visible = false
		_custom_model = data.model_scene.instantiate() as Node3D
		model.add_child(_custom_model)
	else:
		_body_material = StandardMaterial3D.new()
		_body_material.albedo_color = data.body_color
		_body_material.emission = IFRAME_GLOW
		graybox_body.material_override = _body_material


func _spawn_weapon() -> void:
	if data.weapon_scene == null:
		return
	var node: Node = data.weapon_scene.instantiate()
	weapon = node as WeaponBase
	if weapon == null:
		push_error("[Creature] %s: weapon_scene 루트가 WeaponBase가 아님" % data.display_name)
		node.queue_free()
		return
	weapon_mount.add_child(weapon)
	weapon.setup(self)


func _apply_size() -> void:
	var s: Vector3 = Vector3.ONE * get_size()
	model.scale = s
	body_shape.scale = s
	hurtbox.scale = s


func _on_health_damaged(amount: float, source: Node) -> void:
	damaged.emit(amount, source)


func _on_health_died() -> void:
	died.emit(self)


# --- 회피 시각 피드백 ---------------------------------------------------------

func _on_dodge_started(_direction: Vector3) -> void:
	dodge_bubbles.restart()
	dodge_bubbles.emitting = true


func _on_dodge_ended() -> void:
	dodge_bubbles.emitting = false


func _on_iframes_changed(active: bool) -> void:
	if _body_material != null:
		_body_material.emission_enabled = active
		# 무적 동안 살짝 반투명 (DESIGN 4-1: 디버그 겸 피드백)
		_body_material.transparency = (BaseMaterial3D.TRANSPARENCY_ALPHA if active and iframe_translucent
			else BaseMaterial3D.TRANSPARENCY_DISABLED)
		_body_material.albedo_color.a = IFRAME_ALPHA if active and iframe_translucent else 1.0
