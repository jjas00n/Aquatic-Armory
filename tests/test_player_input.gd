extends SceneTree
## 헤드리스 검증: 실제 PlayerController 입력 경로 (A/D 선회, Shift 누르는 동안 대시, 떼면 중단).
## 실행: godot --headless --fixed-fps 60 --path . --script res://tests/test_player_input.gd

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")

var _fails: int = 0


func _initialize() -> void:
	var p: Creature = PLAYER_SCENE.instantiate() as Creature
	root.add_child(p)
	await process_frame
	await physics_frame
	var m: SwimMotor = p.motor
	_check(p.get_collision_layer_value(2), "플레이어 레이어 2")

	# A 누르고 1초: 왼쪽(+yaw)으로 돌면서 전진
	Input.action_press(&"turn_left")
	await _physics_frames(60)
	_check(m.body_yaw > 0.8, "A: 왼쪽 선회 yaw %.2f rad" % m.body_yaw)
	_check(p.velocity.length() > 5.0, "A: 돌면서 전진 속도 %.1f" % p.velocity.length())
	_check(p.global_position.x < -1.0, "A: 왼쪽(-X)으로 휘어감 x=%.1f" % p.global_position.x)
	Input.action_release(&"turn_left")
	var yaw_released: float = m.body_yaw
	await _physics_frames(20)
	_check(absf(m.body_yaw - yaw_released) < 0.01, "A 뗀 뒤 선회 즉시 멈춤 (%.3f)" % (m.body_yaw - yaw_released))

	# D 누르면 바로 반대로
	var yaw_before: float = m.body_yaw
	Input.action_press(&"turn_right")
	await _physics_frames(5)
	_check(m.body_yaw < yaw_before, "D: 즉시 오른쪽 선회")
	Input.action_release(&"turn_right")

	# S = 느린 후진 수영 (무기 동작 창 밖)
	await _physics_frames(240)
	Input.action_press(&"swim_back")
	await _physics_frames(30)
	var back_speed: float = p.velocity.dot(p.global_basis.z)
	_check(back_speed > 0.5 and back_speed <= p.data.max_speed * 0.5 + 0.1, "S: 느린 후진 수영 (%.2f m/s)" % back_speed)
	Input.action_release(&"swim_back")

	# 기본값: Shift 대시 꺼짐 (플레이 테스트 결정)
	var ctrl: PlayerController = p.get_node(^"PlayerController") as PlayerController
	_check(not ctrl.dash_enabled, "Shift 대시 기본 꺼짐")
	Input.action_press(&"dash")
	await _physics_frames(5)
	_check(not m.is_dashing(), "꺼져 있으면 Shift 눌러도 대시 안 함")
	Input.action_release(&"dash")
	await _physics_frames(2)

	# 켜면: Shift 누르는 동안 대시, 떼면 중단
	ctrl.dash_enabled = true
	Input.action_press(&"dash")
	await _physics_frames(2)
	_check(m.is_dashing(), "Shift 누름 → 대시")
	await _physics_frames(40)
	_check(m.is_dashing(), "Shift 유지 0.7초 → 대시 계속")
	Input.action_release(&"dash")
	await _physics_frames(2)
	_check(not m.is_dashing(), "Shift 뗌 → 대시 중단")

	# 계속 누르고 있어도 최대 시간에 끝나고, 다시 누르기 전엔 재시작 안 함
	await _physics_frames(40)
	p.stamina.set_current(p.data.max_stamina)
	Input.action_press(&"dash")
	await _physics_frames(int(p.data.dash_max_duration * 60.0) + 40)
	_check(not m.is_dashing(), "누른 채로 최대 시간 지나면 종료 후 재시작 안 함")
	Input.action_release(&"dash")

	print("[test_player_input] %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(_fails)


func _physics_frames(n: int) -> void:
	for i: int in n:
		await physics_frame


func _check(cond: bool, label: String) -> void:
	if cond:
		print("[test_player_input] OK   ", label)
	else:
		_fails += 1
		push_error("[test_player_input] FAIL " + label)
