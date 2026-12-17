class_name Creature
extends CharacterBody3D
## 모든 생물(플레이어·NPC)의 공통 몸통.
## 움직임은 PlayerController / AIController가 담당하고, 여기는 데이터·컴포넌트 연결만 한다.
## 정면은 -Z (Godot 기본 forward).

signal died(creature: Creature)
signal damaged(amount: float, source: Node)
signal leveled_up(new_level: int)

const LAYER_WORLD: int = 1
const LAYER_PLAYER: int = 2
const LAYER_NPC: int = 3

@export var data: CreatureData
## true면 player 레이어(2), false면 npc 레이어(3)
@export var is_player: bool = false:
	set(value):
		is_player = value
		if is_inside_tree():
			_setup_collision_layers()

var weapon: WeaponBase = null

@onready var health: HealthComponent = %HealthComponent
@onready var growth: GrowthComponent = %GrowthComponent
@onready var motor: SwimMotor = %SwimMotor
@onready var hurtbox: Hurtbox = %Hurtbox
@onready var model: Node3D = %Model
@onready var body_shape: CollisionShape3D = %BodyShape
@onready var weapon_mount: Marker3D = %WeaponMount
@onready var graybox_body: MeshInstance3D = %BodyMesh
@onready var graybox_bill: MeshInstance3D = %BillMesh


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	_setup_collision_layers()
	if data == null:
		push_error("[Creature] %s: data(CreatureData)가 비어 있음" % name)
		return
	_setup_model()
	hurtbox.health = health
	health.setup(data.max_health)
	growth.setup(data)
	health.damaged.connect(_on_health_damaged)
	health.died.connect(_on_health_died)
	growth.leveled_up.connect(_on_growth_leveled_up)
	_spawn_weapon()
	_apply_level_stats()
	motor.setup(self)


# --- 현재 레벨 기준 스탯 ---------------------------------------------------

func get_level() -> int:
	return growth.level


func get_size() -> float:
	return data.base_size * (1.0 + data.size_per_level * (growth.level - 1))


func get_max_health_for_level() -> float:
	return data.max_health + data.health_per_level * (growth.level - 1)


func get_attack_power() -> float:
	return data.base_attack + data.attack_per_level * (growth.level - 1)


func get_turn_speed() -> float:
	var penalty: float = clampf(data.turn_penalty_per_level * (growth.level - 1), 0.0, 0.9)
	return data.turn_speed * (1.0 - penalty)


func is_dead() -> bool:
	return health.is_dead()


## 정면 방향 (월드 기준)
func get_forward() -> Vector3:
	return -global_basis.z


# --- 내부 ------------------------------------------------------------------

func _setup_collision_layers() -> void:
	collision_layer = 0
	set_collision_layer_value(LAYER_PLAYER if is_player else LAYER_NPC, true)
	collision_mask = 0
	set_collision_mask_value(LAYER_WORLD, true)
	set_collision_mask_value(LAYER_PLAYER, true)
	set_collision_mask_value(LAYER_NPC, true)


func _setup_model() -> void:
	if data.model_scene != null:
		graybox_body.visible = false
		graybox_bill.visible = false
		model.add_child(data.model_scene.instantiate())
	else:
		var mat: StandardMaterial3D = StandardMaterial3D.new()
		mat.albedo_color = data.body_color
		graybox_body.material_override = mat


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


func _apply_level_stats() -> void:
	var s: Vector3 = Vector3.ONE * get_size()
	model.scale = s
	body_shape.scale = s
	hurtbox.scale = s
	health.set_max_health(get_max_health_for_level(), true)


func _on_health_damaged(amount: float, source: Node) -> void:
	damaged.emit(amount, source)


func _on_health_died() -> void:
	died.emit(self)


func _on_growth_leveled_up(new_level: int) -> void:
	_apply_level_stats()
	leveled_up.emit(new_level)
