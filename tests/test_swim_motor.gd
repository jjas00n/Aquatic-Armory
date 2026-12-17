extends SceneTree
## 헤드리스 검증: SwimMotor 가속·관성·대시·스태미나·pitch 제한·roll 고정.
## 실행: godot --headless --fixed-fps 60 --path . --script res://tests/test_swim_motor.gd

const CREATURE_SCENE: PackedScene = preload("res://scenes/creatures/creature.tscn")
const SWORDFISH: CreatureData = preload("res://data/creatures/swordfish.tres")

var _fails: int = 0


func _initialize() -> void:
	var c: Creature = CREATURE_SCENE.instantiate() as Creature
	c.data = SWORDFISH
	root.add_child(c)
	await process_frame
	var m: SwimMotor = c.motor

	# 1) 전진 1초 → 최고속도 도달 (가속 20, 최고 12 → 0.6초)
	m.move_input = Vector3(0, 0, 1)
	await _physics_frames(60)
	_check(is_equal_approx(c.velocity.length(), SWORDFISH.max_speed), "전진 최고속도 %.2f" % c.velocity.length())
	_check(c.velocity.dot(Vector3.FORWARD) > 11.9, "정면(-Z)으로 이동")

	# 2) 손 떼기 → 관성으로 서서히 감속 (즉시 멈추지 않음)
	m.move_input = Vector3.ZERO
	await _physics_frames(15)
	var coast: float = c.velocity.length()
	_check(coast > 4.0 and coast < 11.0, "0.25초 후 관성 유지 %.2f" % coast)
	await _physics_frames(180)
	_check(c.velocity.length() < 0.01, "3초 후 정지 %.3f" % c.velocity.length())

	# 3) 누르는 동안 대시 유지: 시작 비용 + 초당 소모, 속도 유지
	var before: float = m.stamina
	_check(m.start_dash(), "대시 시작")
	_check(is_equal_approx(m.stamina, before - SWORDFISH.dash_stamina_cost), "시작 비용 -%.0f" % SWORDFISH.dash_stamina_cost)
	_check(not m.start_dash(), "대시 중 중복 시작 불가")
	await _physics_frames(45)  # 0.75초 유지
	_check(m.is_dashing() and is_equal_approx(c.velocity.length(), SWORDFISH.dash_speed), "0.75초 후에도 대시 속도 %.1f" % c.velocity.length())
	var drained: float = before - SWORDFISH.dash_stamina_cost - m.stamina
	_check(absf(drained - SWORDFISH.dash_stamina_drain * 0.75) < 1.5, "유지 소모 %.1f (≈%.0f)" % [drained, SWORDFISH.dash_stamina_drain * 0.75])

	# 4) 떼면 즉시 중단 → 관성 감속, 쿨다운 중 재시작 불가
	m.stop_dash()
	_check(not m.is_dashing(), "떼면 대시 중단")
	_check(not m.start_dash(), "쿨다운 중 재시작 불가")
	await _physics_frames(20)
	_check(c.velocity.length() < SWORDFISH.dash_speed - 1.0, "중단 후 감속 %.1f" % c.velocity.length())

	# 5) 계속 누르고 있어도 최대 시간이 되면 자동 종료
	m.stamina = SWORDFISH.max_stamina
	await _physics_frames(30)  # 쿨다운 0.5초 해제
	_check(m.start_dash(), "쿨다운 후 재시작")
	await _physics_frames(int(SWORDFISH.dash_max_duration * 60.0) + 3)
	_check(not m.is_dashing(), "최대 %.1f초 후 자동 종료" % SWORDFISH.dash_max_duration)

	# 6) 스태미나가 바닥나면 최대 시간 전이라도 종료, 시작 비용 부족하면 시작 불가
	await _physics_frames(31)
	m.stamina = SWORDFISH.dash_stamina_cost + 5.0
	_check(m.start_dash(), "적은 스태미나로 시작")
	await _physics_frames(15)  # 0.25초 * 40 = 10 소모 → 바닥
	_check(not m.is_dashing(), "스태미나 바닥 → 종료")
	await _physics_frames(31)
	m.stamina = SWORDFISH.dash_stamina_cost - 1.0
	_check(not m.start_dash(), "시작 비용 부족 시 불가")
	await _physics_frames(60)
	_check(m.stamina > SWORDFISH.dash_stamina_cost + 10.0, "스태미나 재생 %.1f" % m.stamina)

	# 7) pitch ±80° 제한 + 대각선 회전 중에도 roll = 0
	m.set_look(1.2, 2.0)
	_check(is_equal_approx(m.target_pitch, deg_to_rad(80.0)), "pitch 80도 제한")
	var max_roll: float = 0.0
	for i: int in 90:
		await physics_frame
		max_roll = maxf(max_roll, absf(c.global_basis.x.y))  # 오른쪽 벡터가 수평이면 roll 0
	_check(max_roll < 0.0001, "회전 중 roll 0 (max %.5f)" % max_roll)
	_check(absf(m.body_pitch - deg_to_rad(80.0)) < 0.05, "몸통이 시선 따라감")

	# 8) 레벨업하면 선회 느려짐
	var turn_lv1: float = c.get_turn_speed()
	c.growth.add_xp(100000.0)
	_check(c.get_turn_speed() < turn_lv1, "레벨5 선회력 %.2f < %.2f" % [c.get_turn_speed(), turn_lv1])

	print("[test_swim_motor] %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(_fails)


func _physics_frames(n: int) -> void:
	for i: int in n:
		await physics_frame


func _check(cond: bool, label: String) -> void:
	if cond:
		print("[test_swim_motor] OK   ", label)
	else:
		_fails += 1
		push_error("[test_swim_motor] FAIL " + label)
