class_name HitBurst
extends CPUParticles3D
## 한 번 터지고 사라지는 파티클 (피격 물보라·피 구름·출발 물 폭발).
## HitBurst.spawn(parent, 위치, 색, 개수, 퍼지는 속도)

const LIFETIME: float = 0.55


static func spawn(parent: Node, world_pos: Vector3, color: Color, amount_count: int = 18,
		speed: float = 4.0, size: float = 0.12) -> HitBurst:
	var p: HitBurst = HitBurst.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = maxi(1, amount_count)
	p.lifetime = LIFETIME
	p.local_coords = false
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = size
	mesh.height = size * 2.0
	mesh.radial_segments = 6
	mesh.rings = 3
	mesh.material = mat
	p.mesh = mesh
	p.direction = Vector3.UP
	p.spread = 180.0
	p.gravity = Vector3(0.0, 1.0, 0.0)  # 물속: 살짝 떠오름
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.damping_min = speed * 1.2
	p.damping_max = speed * 1.8
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	p.color = color
	var ramp: Gradient = Gradient.new()
	ramp.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	p.color_ramp = ramp
	parent.add_child(p)
	p.global_position = world_pos
	p.emitting = true
	p.finished.connect(p.queue_free)
	return p
