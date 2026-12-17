extends Area3D
## test_dodge 전용 테스트 탄. 레이어 7(boss attack hitbox), 마스크 5(player hurtbox).
## 무적인 허트박스는 통과하고(회피 성공), 아니면 맞히고 사라진다.

const LAYER_BOSS_ATTACK: int = 7
const LAYER_PLAYER_HURTBOX: int = 5

@export var speed: float = 14.0
@export var damage: float = 10.0
@export var lifetime: float = 3.0

var direction: Vector3 = Vector3.FORWARD

var _age: float = 0.0
var _evaded: Dictionary[Hurtbox, bool] = {}


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	set_collision_layer_value(LAYER_BOSS_ATTACK, true)
	set_collision_mask_value(LAYER_PLAYER_HURTBOX, true)
	monitoring = true
	monitorable = false
	var shape: CollisionShape3D = CollisionShape3D.new()
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = 0.35
	shape.shape = sphere
	add_child(shape)
	var mesh: MeshInstance3D = MeshInstance3D.new()
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 0.35
	sm.height = 0.7
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.25, 0.2)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.2, 0.1)
	sm.material = mat
	mesh.mesh = sm
	add_child(mesh)
	area_entered.connect(_on_area_entered)


func _physics_process(delta: float) -> void:
	global_position += direction * speed * delta
	_age += delta
	if _age >= lifetime:
		queue_free()


func _on_area_entered(area: Area3D) -> void:
	var hurtbox: Hurtbox = area as Hurtbox
	if hurtbox == null or _evaded.has(hurtbox):
		return
	if hurtbox.is_invincible():
		_evaded[hurtbox] = true  # 회피 성공: 통과해서 계속 날아감
		hurtbox.receive_hit(damage, self)  # hit_evaded 시그널용
		return
	hurtbox.receive_hit(damage, self)
	queue_free()
