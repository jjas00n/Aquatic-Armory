extends SceneTree
## 헤드리스 검증: 카메라(3인칭 SpringArm · aim 1인칭 보간) + 록온(대상 선택 · 부위 전환 · 공전 · 자동 해제).
## 실행: godot --headless --fixed-fps 60 --path . --script res://tests/test_lock_on.gd

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")

var _fails: int = 0
var _player: Creature
var _rig: CameraRig
var _lock: LockOn


func _initialize() -> void:
	_player = PLAYER_SCENE.instantiate() as Creature
	root.add_child(_player)
	await process_frame
	await _frames(2)
	_rig = _player.get_node("CameraRig") as CameraRig
	_lock = _player.get_node("LockOn") as LockOn

	await _test_third_person()
	await _test_aim()
	await _test_lock_on()

	print("[test_lock_on] %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(_fails)


# --- 1) 3인칭: 뒤쪽 arm_length 거리, 벽에 닿으면 당겨짐 -------------------------
func _test_third_person() -> void:
	var cam: Camera3D = _rig.camera
	var pivot: Vector3 = _player.global_position + Vector3.UP * _rig.height_offset
	var dist: float = cam.global_position.distance_to(pivot)
	_check(absf(dist - _rig.arm_length) < 0.3, "3인칭 거리 %.2f (≈%.1f)" % [dist, _rig.arm_length])
	_check(cam.global_position.z > 3.0, "카메라가 플레이어 뒤(+Z)에 있음")
	_check(cam.current, "리그 카메라가 현재 카메라")

	var wall: StaticBody3D = _make_wall(Vector3(0, 0.9, 2.5), Vector3(8, 8, 0.5))
	await _frames(3)
	dist = cam.global_position.distance_to(pivot)
	_check(dist < 2.4, "뒤에 벽 → 카메라 당겨짐 %.2f" % dist)
	wall.queue_free()
	await _frames(3)
	dist = cam.global_position.distance_to(pivot)
	_check(dist > _rig.arm_length - 0.3, "벽 치우면 원래 거리 %.2f" % dist)


# --- 2) aim: 0.2초 보간 → 눈 위치, 몸 숨기고 부리만 -------------------------------
func _test_aim() -> void:
	Input.action_press(&"aim")
	await _frames(6)  # 0.1초: 보간 중
	var mid: float = _rig.camera.global_position.distance_to(_player.eye.global_position)
	_check(mid > 0.3, "0.1초엔 아직 보간 중 (눈까지 %.2f)" % mid)
	await _frames(10)
	_check(_rig.camera.global_position.distance_to(_player.eye.global_position) < 0.02, "0.2초 후 눈 위치")
	_check(not _player.graybox_body.visible and _player.graybox_bill.visible, "1인칭: 몸 숨김, 부리 보임")
	var bill_tip: Vector3 = _player.graybox_bill.global_position + _player.get_forward() * 0.5
	var screen: Vector2 = _rig.camera.unproject_position(bill_tip)
	var size: Vector2 = _rig.camera.get_viewport().get_visible_rect().size
	_check(absf(screen.x - size.x * 0.5) < size.x * 0.05 and screen.y > size.y * 0.5,
		"부리 끝이 화면 아래 중앙 (%.0f, %.0f / %s)" % [screen.x, screen.y, size])
	Input.action_release(&"aim")
	await _frames(16)
	_check(_player.graybox_body.visible, "조준 해제 → 몸 다시 보임")
	var dist: float = _rig.camera.global_position.distance_to(_player.global_position + Vector3.UP * _rig.height_offset)
	_check(absf(dist - _rig.arm_length) < 0.3, "3인칭 복귀 %.2f" % dist)


# --- 3) 록온 ---------------------------------------------------------------------
func _test_lock_on() -> void:
	var a: Node3D = _make_target("A", Vector3(0, 0, -10))
	var b: Node3D = _make_target("B", Vector3(6, 2, -22))
	var behind: Node3D = _make_target("Behind", Vector3(0, 0, 6))  # 더 가깝지만 카메라 뒤
	await _frames(2)

	await _tap(&"lock_on")
	_check(_lock.target == a, "정면의 가장 가까운 대상(A) 선택 (%s)" % [_lock.target.name if _lock.target else "없음"])
	_check(_lock.point != null and _lock.point.name == "Head", "기본 부위 = priority 높은 Head")
	_check(_rig.lock_marker.visible, "록온 마커 표시")

	# 부위 전환: 화면상 오른쪽 = Tail(+X), 왼쪽 = Head(-X)
	await _frames(20)
	_lock.add_switch_input(30.0)
	_check(_lock.point.name == "Head", "임계값(60px) 미만이면 전환 안 함")
	_lock.add_switch_input(40.0)
	_check(_lock.point.name == "Tail", "마우스 오른쪽 → 오른쪽 부위 Tail")
	_lock.add_switch_input(-80.0)
	_check(_lock.point.name == "Head", "마우스 왼쪽 → Head")

	# 몸이 대상을 향함 + 카메라가 대상을 화면 중앙~위쪽에
	await _frames(30)
	var to_point: Vector3 = (_lock.get_point_position() - _player.global_position).normalized()
	_check(_player.get_forward().dot(to_point) > 0.97, "몸이 대상을 향함")
	var screen: Vector2 = _rig.camera.unproject_position(_lock.get_point_position())
	var size: Vector2 = _rig.camera.get_viewport().get_visible_rect().size
	_check(absf(screen.x - size.x * 0.5) < size.x * 0.1 and screen.y < size.y * 0.5 and screen.y > size.y * 0.15,
		"대상이 화면 중앙~위쪽 (%.0f, %.0f)" % [screen.x, screen.y])

	# 대상이 위로 올라가도 카메라 피치 자동 보정
	a.position.y = 9.0
	await _frames(60)
	screen = _rig.camera.unproject_position(_lock.get_point_position())
	_check(screen.y > 0.0 and screen.y < size.y * 0.5 and not _rig.camera.is_position_behind(_lock.get_point_position()),
		"대상이 위로 가도 화면 안 (y=%.0f)" % screen.y)
	a.position.y = 0.0
	await _frames(30)

	# 공전: D 2초 → 거리 유지, 대상 주위로 각도 이동
	var center: Vector3 = _lock.get_point_position()
	var start_dir: Vector3 = (_player.global_position - center) * Vector3(1, 0, 1)
	var start_dist: float = _player.global_position.distance_to(center)
	Input.action_press(&"turn_right")
	await _frames(120)
	Input.action_release(&"turn_right")
	var end_dir: Vector3 = (_player.global_position - center) * Vector3(1, 0, 1)
	var end_dist: float = _player.global_position.distance_to(center)
	_check(absf(end_dist - start_dist) < 1.5, "공전 중 거리 유지 %.1f → %.1f" % [start_dist, end_dist])
	_check(rad_to_deg(start_dir.angle_to(end_dir)) > 60.0, "대상 주위로 %.0f도 공전" % rad_to_deg(start_dir.angle_to(end_dir)))
	await _frames(60)

	# Shift + A: 록온 유지한 채 왼쪽으로 빠르게 공전 (대상 쪽으로 돌진하지 않음) — 대시는 기본 꺼져 있어 켜고 확인
	(_player.get_node(^"PlayerController") as PlayerController).dash_enabled = true
	_player.stamina.set_current(100.0)
	center = _lock.get_point_position()
	start_dir = (_player.global_position - center) * Vector3(1, 0, 1)
	start_dist = _player.global_position.distance_to(center)
	Input.action_press(&"turn_left")
	await _frames(2)
	Input.action_press(&"dash")
	await _frames(45)
	_check(_player.motor.is_dashing(), "Shift+A: 대시 중")
	Input.action_release(&"dash")
	Input.action_release(&"turn_left")
	end_dir = (_player.global_position - center) * Vector3(1, 0, 1)
	end_dist = _player.global_position.distance_to(center)
	_check(_lock.is_locked(), "대시 공전 중 록온 유지")
	_check(absf(end_dist - start_dist) < 2.5, "대시 공전 거리 유지 %.1f → %.1f" % [start_dist, end_dist])
	var swept: float = rad_to_deg(start_dir.signed_angle_to(end_dir, Vector3.UP))
	# 대상을 보고 왼쪽 = 위에서 볼 때 시계 방향 (signed_angle < 0)
	_check(swept < -60.0, "대시로 왼쪽 공전 %.0f도 (0.75초)" % swept)
	await _frames(60)

	# 다시 누르면 해제
	await _tap(&"lock_on")
	_check(not _lock.is_locked() and not _rig.lock_marker.visible, "다시 누르면 해제")

	# 대상이 사라지면 자동 해제
	await _tap(&"lock_on")
	var locked_target: Node3D = _lock.target
	_check(locked_target != null, "재록온")
	locked_target.queue_free()
	await _frames(3)
	_check(not _lock.is_locked(), "대상 사라지면 자동 해제")

	# 너무 멀어지면 자동 해제
	await _tap(&"lock_on")
	var t2: Node3D = _lock.target
	_check(t2 != null, "다른 대상 록온 (%s)" % [t2.name if t2 else "없음"])
	if t2 != null:
		t2.global_position = _player.global_position + Vector3(0, 0, -(_lock.break_range + 5.0))
		await _frames(3)
		_check(not _lock.is_locked(), "break_range 밖이면 자동 해제")
	b.queue_free()
	behind.queue_free()


# --- 유틸 -------------------------------------------------------------------------
func _make_target(target_name: String, pos: Vector3) -> Node3D:
	var t: Node3D = Node3D.new()
	t.name = target_name
	t.add_to_group(&"lockable")
	t.position = pos
	var head: LockOnPoint = LockOnPoint.new()
	head.name = "Head"
	head.priority = 1
	head.position = Vector3(-1.0, 0.0, 0.0)
	var tail: LockOnPoint = LockOnPoint.new()
	tail.name = "Tail"
	tail.position = Vector3(1.0, 0.0, 0.0)
	t.add_child(head)
	t.add_child(tail)
	root.add_child(t)
	return t


func _make_wall(pos: Vector3, size: Vector3) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = pos
	root.add_child(body)
	return body


func _tap(action: StringName) -> void:
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)


func _frames(n: int) -> void:
	for i: int in n:
		await physics_frame
	await process_frame


func _check(cond: bool, label: String) -> void:
	if cond:
		print("[test_lock_on] OK   ", label)
	else:
		_fails += 1
		push_error("[test_lock_on] FAIL " + label)
