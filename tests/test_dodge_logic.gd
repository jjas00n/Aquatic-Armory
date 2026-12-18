extends SceneTree
## 헤드리스 검증: 공용 스태미나 · 회피(거리·무적·비용·쿨다운) · 입력 버퍼 · 회피 시각 피드백.
## 실행: godot --headless --fixed-fps 60 --path . --script res://tests/test_dodge_logic.gd

const CREATURE_SCENE: PackedScene = preload("res://scenes/creatures/creature.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const SWORDFISH: CreatureData = preload("res://data/creatures/swordfish.tres")

var _fails: int = 0


func _initialize() -> void:
	await _test_stamina()
	await _test_dodge_motor()
	await _test_controller_buffer()
	print("[test_dodge_logic] %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(_fails)


# --- 1) 공용 스태미나: 지연 후 회복 ------------------------------------------
func _test_stamina() -> void:
	var c: Creature = _spawn_creature()
	await process_frame
	var st: StaminaComponent = c.stamina
	_check(is_equal_approx(st.current, 100.0), "스태미나 최대 100")
	_check(st.try_consume(30.0), "30 소모")
	_check(not st.try_consume(80.0), "부족하면 소모 안 됨")
	_check(is_equal_approx(st.current, 70.0), "부족 시도는 값 변화 없음")
	await _physics_frames(33)  # 0.55초: 아직 지연 중
	_check(is_equal_approx(st.current, 70.0), "0.6초 지연 동안 회복 없음 (%.1f)" % st.current)
	await _physics_frames(33)  # +0.55초 → 지연 끝나고 약 0.5초 회복
	_check(st.current > 85.0 and st.current < 95.0, "이후 초당 40 회복 (%.1f)" % st.current)
	c.queue_free()
	await process_frame


# --- 2) 회피: 거리 4m · 무적 0.2초 · 비용 25 · 쿨다운 · 부족 시 불가 ------------
func _test_dodge_motor() -> void:
	var c: Creature = _spawn_creature()
	await process_frame
	var m: SwimMotor = c.motor
	var st: StaminaComponent = c.stamina
	var evaded: Array[float] = []
	c.hurtbox.hit_evaded.connect(func(d: float, _s: Node) -> void: evaded.append(d))

	_check(m.dodge(Vector3.ZERO), "회피 시작 (입력 없음 → 뒤로)")
	_check(is_equal_approx(st.current, 100.0 - SWORDFISH.dodge_stamina_cost), "회피 비용 %.0f" % SWORDFISH.dodge_stamina_cost)
	_check(c.health.invincible and m.has_iframes(), "무적 ON")
	_check(c.dodge_bubbles.emitting, "물방울 파티클 ON")
	_check(c.dodge_bubbles.amount == 40 and c.dodge_bubbles.emission_shape == CPUParticles3D.EMISSION_SHAPE_SPHERE
		and not c.dodge_bubbles.local_coords and c.dodge_bubbles.color_ramp != null, "파티클 설정 로드됨")
	_check(c._body_material.emission_enabled, "무적 동안 몸 발광")
	c.hurtbox.receive_hit(50.0, null)
	_check(is_equal_approx(c.health.current_health, 100.0) and evaded.size() == 1, "무적 중 피격 무시 (회피 성공 시그널)")
	_check(not m.dodge(Vector3.ZERO), "회피 중 재회피 불가")

	var frames: int = 0
	while m.is_dodging() and frames < 60:
		await physics_frame
		frames += 1
	var traveled: float = c.global_position.z  # 정면 -Z → 뒤는 +Z
	_check(absf(traveled - SWORDFISH.dodge_distance) < 0.05, "뒤로 %.2fm 이동 (목표 %.1f)" % [traveled, SWORDFISH.dodge_distance])
	_check(absf(frames / 60.0 - SWORDFISH.dodge_duration) < 0.04, "돌진 시간 %.2f초" % (frames / 60.0))
	_check(not c.health.invincible, "무적 OFF (0.2초 지남)")
	_check(not c._body_material.emission_enabled, "발광 OFF")
	c.hurtbox.receive_hit(10.0, null)
	_check(is_equal_approx(c.health.current_health, 90.0), "무적 끝나면 피격")
	await physics_frame
	_check(c.velocity.length() <= SWORDFISH.dodge_exit_speed + 0.01, "회피 후 속도 %.1f (미끄러짐 억제)" % c.velocity.length())

	_check(not m.dodge(Vector3(0, 0, 1)), "쿨다운 중 불가")
	await _physics_frames(int(SWORDFISH.dodge_cooldown * 60.0) + 2)
	var start: Vector3 = c.global_position
	_check(m.dodge(Vector3(0, 0, 1)), "쿨다운 후 앞으로 회피")
	await _physics_frames(int(SWORDFISH.dodge_duration * 60.0) + 2)
	var moved: Vector3 = c.global_position - start
	_check(moved.z < -3.9, "앞(-Z)으로 이동 %.2f" % moved.z)

	await _physics_frames(int(SWORDFISH.dodge_cooldown * 60.0) + 2)
	st.set_current(SWORDFISH.dodge_stamina_cost - 1.0)
	_check(not m.dodge(Vector3.ZERO), "스태미나 부족 시 회피 불가")
	_check(not m.start_dash() or st.current >= SWORDFISH.dash_stamina_cost, "스태미나 부족 시 대시 불가")
	c.queue_free()
	await process_frame


# --- 3) 컨트롤러 + 입력 버퍼 ---------------------------------------------------
func _test_controller_buffer() -> void:
	var p: Creature = PLAYER_SCENE.instantiate() as Creature
	root.add_child(p)
	await process_frame
	await physics_frame
	var m: SwimMotor = p.motor
	# Shift 대시는 기본 꺼짐 — 회피↔대시 연계 로직 확인을 위해 켬
	(p.get_node(^"PlayerController") as PlayerController).dash_enabled = true
	_check(p.hurtbox.get_collision_layer_value(5), "플레이어 허트박스 = 레이어 5")

	# Space 회피 (W 누른 채 → 앞으로)
	Input.action_press(&"swim_forward")
	await _tap(&"dodge")
	_check(m.is_dodging(), "Space → 회피")
	Input.action_release(&"swim_forward")

	# 회피 중 Shift 누른 채 유지 → 회피 끝나자마자 대시
	Input.action_press(&"dash")
	await _physics_frames(2)
	_check(m.is_dodging() and not m.is_dashing(), "회피 중엔 대시 안 됨")
	while m.is_dodging():
		await physics_frame
	await physics_frame
	_check(m.is_dashing(), "회피 끝나자마자 누르고 있던 대시 실행")
	Input.action_release(&"dash")
	await _physics_frames(2)
	_check(not m.is_dashing(), "Shift 떼면 대시 중단")

	# 회피 직후 쿨다운이 끝나기 0.1초 전에 누른 회피 → 쿨다운 끝나면 실행 (버퍼)
	await _physics_frames(60)
	p.stamina.set_current(100.0)
	await _tap(&"dodge")
	while m.is_dodging():
		await physics_frame
	await _physics_frames(int((SWORDFISH.dodge_cooldown - 0.1) * 60.0) - 2)
	await _tap(&"dodge")
	_check(not m.is_dodging(), "쿨다운 중이라 바로는 안 나감")
	await _physics_frames(8)
	_check(m.is_dodging(), "0.15초 안에 쿨다운 끝 → 버퍼된 회피 실행")

	# 너무 일찍 누른 입력(버퍼 0.15초 초과)은 버려짐
	while m.is_dodging():
		await physics_frame
	await _tap(&"dodge")  # 쿨다운 0.35초 남음 → 0.15초 뒤 만료
	await _physics_frames(int(SWORDFISH.dodge_cooldown * 60.0) + 5)
	_check(not m.is_dodging(), "버퍼 시간 지난 입력은 버려짐")
	p.queue_free()
	await process_frame


# --- 유틸 ----------------------------------------------------------------------
func _spawn_creature() -> Creature:
	var c: Creature = CREATURE_SCENE.instantiate() as Creature
	c.data = SWORDFISH
	root.add_child(c)
	return c


## 눌렀다 떼기 (just_pressed 한 번).
## physics_frame 시그널은 노드 _physics_process 직전에 오므로 2프레임 눌러야 컨트롤러가 본다.
func _tap(action: StringName) -> void:
	Input.action_press(action)
	await physics_frame
	await physics_frame
	Input.action_release(action)


func _physics_frames(n: int) -> void:
	for i: int in n:
		await physics_frame


func _check(cond: bool, label: String) -> void:
	if cond:
		print("[test_dodge_logic] OK   ", label)
	else:
		_fails += 1
		push_error("[test_dodge_logic] FAIL " + label)
