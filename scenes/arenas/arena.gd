class_name Arena
extends Node3D
## 보스 아레나 공용 스크립트 (원형 수중 아레나).
## 바닥 메시·충돌, 원형 경계벽, 수면 천장을 export 값으로 코드 생성한다.
## 경계 근처에선 안쪽으로 미는 물살 + 입자, 깊이에 따라 환경이 어두워진다.
## 자식 노드(이름 고정): WorldEnvironment, Floor(Mesh, Shape), Surface(Shape), Boundary,
##   PlayerSpawn, MarineSnow, BoundaryCurrent

const LAYER_WORLD: int = 1
const PLAYER_GROUP: StringName = &"player"
## 엄폐물 (작살 등 투사체가 꽂힘). Rocks 아래 자식이 자동으로 들어감
const COVER_GROUP: StringName = &"cover"

@export_group("Shape")
## 아레나 반지름 (m). 경계벽이 여기에 선다.
@export var radius: float = 30.0
## 수면 높이 (위로 못 나감)
@export var surface_y: float = 0.0
## 중앙 바닥 깊이 (수면 기준, 양수)
@export var floor_depth: float = 20.0
## 가장자리에서 바닥이 올라오는 높이 (그릇 모양)
@export var rim_rise: float = 4.0
## 바닥 굴곡 높이 (± m)
@export var floor_noise_height: float = 1.2
@export var floor_noise_seed: int = 3
## 바닥 메시 크기는 반지름보다 이만큼 넓게 (벽 밖 빈 공간이 안 보이게)
@export var floor_margin: float = 8.0
@export var floor_resolution: int = 64
@export var boundary_segments: int = 32
@export var floor_material: Material

@export_group("Boundary Current")
## 벽에서 이 거리 안으로 들어오면 물살이 안쪽으로 밀어냄
@export var current_range: float = 4.0
## 벽에 붙었을 때 미는 세기 (m/s²)
@export var current_strength: float = 18.0

@export_group("Atmosphere")
@export var shallow_color: Color = Color(0.1, 0.42, 0.52)
@export var deep_color: Color = Color(0.02, 0.09, 0.15)
@export var shallow_ambient: float = 0.8
@export var deep_ambient: float = 0.3

var _env: Environment

@onready var player_spawn: Marker3D = $PlayerSpawn
@onready var marine_snow: CPUParticles3D = $MarineSnow
@onready var boundary_current: CPUParticles3D = $BoundaryCurrent


func _ready() -> void:
	_env = ($WorldEnvironment as WorldEnvironment).environment
	_build_floor()
	_build_surface()
	_build_boundary()
	var rocks: Node = get_node_or_null(^"Rocks")
	if rocks != null:
		for rock: Node in rocks.get_children():
			rock.add_to_group(COVER_GROUP)


func get_spawn_transform() -> Transform3D:
	return player_spawn.global_transform


## (x, z)에서의 바닥 높이 (월드 y)
func get_floor_height(x: float, z: float) -> float:
	return _floor_height(x, z, _make_noise())


func get_player() -> Creature:
	return get_tree().get_first_node_in_group(PLAYER_GROUP) as Creature


func _physics_process(delta: float) -> void:
	var player: Creature = get_player()
	if player != null:
		_apply_boundary_current(player, delta)


func _process(_delta: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	_update_atmosphere(cam.global_position.y)
	marine_snow.global_position = cam.global_position


# --- 경계 물살 ------------------------------------------------------------------

func _apply_boundary_current(body: Creature, delta: float) -> void:
	var flat: Vector3 = (body.global_position - global_position) * Vector3(1, 0, 1)
	var dist: float = flat.length()
	var edge_dist: float = radius - dist
	if edge_dist > current_range or dist < 0.01:
		boundary_current.emitting = false
		return
	var inward: Vector3 = -flat / dist
	var closeness: float = clampf(1.0 - edge_dist / current_range, 0.0, 1.0)
	body.velocity += inward * current_strength * closeness * delta
	# 입자: 벽 쪽 지점에서 안쪽으로 흐르는 물살
	boundary_current.global_position = global_position + flat / dist * (radius - 0.5) + Vector3.UP * (body.global_position.y - global_position.y)
	boundary_current.direction = inward
	boundary_current.emitting = true


# --- 분위기 ---------------------------------------------------------------------

## 깊이 비율 0(수면) ~ 1(바닥)
func get_depth_ratio(y: float) -> float:
	return clampf((surface_y - (y - global_position.y)) / floor_depth, 0.0, 1.0)


func _update_atmosphere(camera_y: float) -> void:
	var t: float = get_depth_ratio(camera_y)
	var col: Color = shallow_color.lerp(deep_color, t)
	_env.background_color = col
	_env.fog_light_color = col
	_env.ambient_light_energy = lerpf(shallow_ambient, deep_ambient, t)


# --- 생성 -----------------------------------------------------------------------

func _make_noise() -> FastNoiseLite:
	var noise: FastNoiseLite = FastNoiseLite.new()
	noise.seed = floor_noise_seed
	noise.frequency = 0.06
	return noise


func _floor_height(x: float, z: float, noise: FastNoiseLite) -> float:
	var r: float = Vector2(x, z).length()
	var bowl: float = rim_rise * smoothstep(radius * 0.6, radius + floor_margin * 0.5, r)
	return surface_y - floor_depth + bowl + noise.get_noise_2d(x, z) * floor_noise_height


func _build_floor() -> void:
	var noise: FastNoiseLite = _make_noise()
	var half: float = radius + floor_margin
	var n: int = maxi(2, floor_resolution)
	var step: float = half * 2.0 / n
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for iz: int in n:
		for ix: int in n:
			var x0: float = -half + ix * step
			var z0: float = -half + iz * step
			var a: Vector3 = Vector3(x0, _floor_height(x0, z0, noise), z0)
			var b: Vector3 = Vector3(x0 + step, _floor_height(x0 + step, z0, noise), z0)
			var c: Vector3 = Vector3(x0, _floor_height(x0, z0 + step, noise), z0 + step)
			var d: Vector3 = Vector3(x0 + step, _floor_height(x0 + step, z0 + step, noise), z0 + step)
			# 삼각형 a-b-c / b-d-c (위에서 본 감김 방향 → 앞면이 위를 향하는지는 테스트·스크린샷으로 확인)
			st.add_vertex(a)
			st.add_vertex(b)
			st.add_vertex(c)
			st.add_vertex(b)
			st.add_vertex(d)
			st.add_vertex(c)
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	var floor_mesh: MeshInstance3D = $Floor/Mesh
	floor_mesh.mesh = mesh
	floor_mesh.material_override = floor_material
	($Floor/Shape as CollisionShape3D).shape = mesh.create_trimesh_shape()
	($Floor as StaticBody3D).collision_layer = 1 << (LAYER_WORLD - 1)


func _build_surface() -> void:
	var shape: WorldBoundaryShape3D = WorldBoundaryShape3D.new()
	# 법선이 아래(-Y) → 평면 위쪽이 막힌 공간 (수면 위로 못 나감)
	shape.plane = Plane(Vector3.DOWN, -surface_y)
	($Surface/Shape as CollisionShape3D).shape = shape
	($Surface as StaticBody3D).collision_layer = 1 << (LAYER_WORLD - 1)


func _build_boundary() -> void:
	var body: StaticBody3D = $Boundary
	body.collision_layer = 1 << (LAYER_WORLD - 1)
	var height: float = floor_depth + rim_rise + 10.0
	var seg_len: float = TAU * radius / boundary_segments * 1.15
	for i: int in boundary_segments:
		var angle: float = TAU * i / boundary_segments
		var dir: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		var box: BoxShape3D = BoxShape3D.new()
		box.size = Vector3(seg_len, height, 2.0)
		var cs: CollisionShape3D = CollisionShape3D.new()
		cs.shape = box
		cs.position = dir * (radius + 1.0) + Vector3.UP * (surface_y - height * 0.5 + 2.0)
		# 박스의 Z축(두께)을 바깥 방향으로
		cs.basis = Basis.looking_at(-dir, Vector3.UP)
		body.add_child(cs)
