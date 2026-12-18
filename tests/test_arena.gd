extends SceneTree
## 헤드리스 검증: shallow_bay 아레나 (스폰·수면 천장·바닥·원형 경계·물살·분위기·카메라 vs 수면).
## 실행: godot --headless --fixed-fps 60 --path . --script res://tests/test_arena.gd

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")

var _fails: int = 0
var _arena: Arena
var _player: Creature
var _ctrl: PlayerController


func _initialize() -> void:
	var main: Node = MAIN_SCENE.instantiate()
	root.add_child(main)
	await process_frame
	await _frames(2)
	_arena = main.get_node("Arena") as Arena
	_player = main.get_node("Player") as Creature
	_ctrl = _player.get_node("PlayerController") as PlayerController
	# 메인 씬의 보스가 공격해서 플레이어를 밀면 물살·이동 검사가 흔들림 → 보스 AI 정지
	for b: Node in get_nodes_in_group(&"boss"):
		b.set_physics_process(false)

	# 1) 스폰
	var spawn: Transform3D = _arena.get_spawn_transform()
	_check(_player.global_position.distance_to(spawn.origin) < 0.2, "입구(PlayerSpawn)에서 시작 %s" % _player.global_position)
	_check(_player.get_forward().dot(Vector3.FORWARD) > 0.99, "아레나 중앙(-Z)을 보고 시작")
	_check(_arena.get_node("Rocks").get_child_count() >= 4, "엄폐 바위 %d개" % _arena.get_node("Rocks").get_child_count())
	_check(_arena.has_node("BoatAnchor"), "보트 자리 Marker3D")

	# 2) 수면 위로 못 나감
	_player.teleport(Transform3D(Basis.IDENTITY, Vector3(0, -3, 0)))
	_ctrl.look_pitch = deg_to_rad(80.0)
	var max_y: float = -INF
	Input.action_press(&"swim_forward")
	for i: int in 180:
		await physics_frame
		max_y = maxf(max_y, _player.global_position.y)
	Input.action_release(&"swim_forward")
	_check(max_y < _arena.surface_y, "위로 3초 헤엄쳐도 수면 아래 (최고 y=%.2f)" % max_y)

	# 3) 수면 근처에서 카메라도 수면 아래 (SpringArm이 수면에 막힘)
	_player.teleport(Transform3D(Basis.IDENTITY, Vector3(0, -1.2, 0)))
	_ctrl.look_pitch = deg_to_rad(-45.0)
	await _frames(10)
	var cam_y: float = _ctrl.camera_rig.camera.global_position.y
	_check(cam_y < _arena.surface_y, "수면 근처에서 카메라도 수면 아래 (y=%.2f)" % cam_y)

	# 4) 바닥 뚫고 못 내려감
	_player.teleport(Transform3D(Basis.IDENTITY, Vector3(-3, -12, -3)))
	_ctrl.look_pitch = deg_to_rad(-80.0)
	var min_clear: float = INF
	Input.action_press(&"swim_forward")
	for i: int in 180:
		await physics_frame
		var p: Vector3 = _player.global_position
		min_clear = minf(min_clear, p.y - _arena.get_floor_height(p.x, p.z))
	Input.action_release(&"swim_forward")
	_check(min_clear > 0.0, "아래로 3초 헤엄쳐도 바닥 위 (최소 여유 %.2fm)" % min_clear)

	# 5) 원형 경계: 바깥으로 대시+전진해도 반지름 안
	_player.teleport(Transform3D(Basis.looking_at(Vector3.BACK), Vector3(0, -10, 18)))
	await _frames(2)
	var max_r: float = 0.0
	Input.action_press(&"swim_forward")
	Input.action_press(&"dash")
	for i: int in 240:
		await physics_frame
		max_r = maxf(max_r, _flat_dist(_player.global_position))
	Input.action_release(&"dash")
	Input.action_release(&"swim_forward")
	_check(max_r < _arena.radius, "바깥으로 4초 돌진해도 반지름 안 (최대 %.2f / %.0f)" % [max_r, _arena.radius])

	# 6) 물살: 벽 근처에서 가만히 있으면 안쪽으로 밀려남 + 입자
	_player.teleport(Transform3D(Basis.IDENTITY, Vector3(0, -10, _arena.radius - 1.5)))
	await _frames(3)
	_check(_arena.boundary_current.emitting, "벽 근처 물살 입자 ON")
	var r0: float = _flat_dist(_player.global_position)
	await _frames(60)
	var r1: float = _flat_dist(_player.global_position)
	_check(r1 < r0 - 0.5, "물살이 안쪽으로 밀어냄 %.2f → %.2f" % [r0, r1])
	_player.teleport(Transform3D(Basis.IDENTITY, Vector3(0, -10, 10)))
	await _frames(3)
	_check(not _arena.boundary_current.emitting, "중앙 쪽에선 물살 입자 OFF")

	# 7) 깊이별 어두움
	var env: Environment = (_arena.get_node("WorldEnvironment") as WorldEnvironment).environment
	_arena._update_atmosphere(-1.0)
	var shallow_lum: float = env.background_color.get_luminance()
	var shallow_amb: float = env.ambient_light_energy
	_arena._update_atmosphere(-19.0)
	var deep_lum: float = env.background_color.get_luminance()
	_check(deep_lum < shallow_lum * 0.5 and env.ambient_light_energy < shallow_amb,
		"깊을수록 어두움 (배경 %.2f → %.2f)" % [shallow_lum, deep_lum])

	print("[test_arena] %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(_fails)


func _flat_dist(p: Vector3) -> float:
	return Vector2(p.x - _arena.global_position.x, p.z - _arena.global_position.z).length()


func _frames(n: int) -> void:
	for i: int in n:
		await physics_frame
	await process_frame


func _check(cond: bool, label: String) -> void:
	if cond:
		print("[test_arena] OK   ", label)
	else:
		_fails += 1
		push_error("[test_arena] FAIL " + label)
