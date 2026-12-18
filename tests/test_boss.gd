extends SceneTree
## 헤드리스 검증: Boss 베이스 (상태머신 · 예고 · 애니메이션 히트박스 타이밍 · 회피 · 경직/그로기 · 약점 · 페이즈 · 사망).
## 실행: godot --headless --fixed-fps 60 --path . --script res://tests/test_boss.gd

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const BOSS_SCENE: PackedScene = preload("res://scenes/bosses/sandbag/sandbag_boss.tscn")
const CHARGE: BossAttack = preload("res://data/bosses/sandbag/charge.tres")
const SHOCKWAVE: BossAttack = preload("res://data/bosses/sandbag/shockwave.tres")

var _fails: int = 0
var _boss: Boss
var _player: Creature
var _started: Array[BossAttack] = []
var _phases: Array[int] = []
var _died: bool = false


func _initialize() -> void:
	_player = PLAYER_SCENE.instantiate() as Creature
	root.add_child(_player)
	# 헤드리스는 프레임이 실제 시간보다 빨리 돌아 피격 히트스톱(실제 시간)이 타이밍을 늘림 → 끔
	_player.data.hit_stop_on_hurt = 0.0
	_boss = BOSS_SCENE.instantiate() as Boss
	_boss.rng_seed = 42
	root.add_child(_boss)
	await process_frame
	await _frames(2)
	_boss.attack_started.connect(func(a: BossAttack) -> void: _started.append(a))
	_boss.phase_changed.connect(func(p: int) -> void: _phases.append(p))
	_boss.died.connect(func() -> void: _died = true)

	await _test_setup()
	await _test_charge()
	await _test_charge_dodged()
	await _test_shockwave()
	await _test_stagger_groggy()
	await _test_weakpoint_and_numbers()
	await _test_phase_and_death()

	print("[test_boss] %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(_fails)


func _test_setup() -> void:
	_check(_boss.is_in_group(&"lockable") and _boss.is_in_group(&"boss"), "보스 그룹 lockable·boss")
	_check(_boss.attacks.size() == 2, "패턴 2개 로드 (%d)" % _boss.attacks.size())
	_check(_boss.get_hurtboxes().size() == 2, "허트박스 2개 (몸통 + 약점)")
	var all_layer6: bool = true
	for hb: Hurtbox in _boss.get_hurtboxes():
		all_layer6 = all_layer6 and hb.get_collision_layer_value(6) and not hb.get_collision_layer_value(5)
	_check(all_layer6, "보스 허트박스 = 레이어 6")
	_check(_boss.anim.has_animation(&"attack_Charge") and _boss.anim.has_animation(&"attack_Shockwave"), "패턴 애니메이션 자동 생성")
	var hb: Hitbox = _boss.get_hitbox(CHARGE)
	_check(hb.get_collision_layer_value(7) and hb.get_collision_mask_value(5) and not hb.active, "돌진 히트박스: 레이어 7 → 마스크 5, 꺼짐")
	_check(is_equal_approx(hb.damage, CHARGE.damage), "히트박스 피해 = BossAttack.damage")


# 플레이어를 보스 정면 10m에 → 돌진만 사용 가능 (충격파는 7m 이내)
func _test_charge() -> void:
	_player.teleport(Transform3D(Basis.IDENTITY, _boss.global_position + _boss.get_forward() * 10.0))
	_player.health.setup(100.0)
	var attack: BossAttack = await _wait_attack_start(4.0)
	_check(attack == CHARGE, "10m 거리 → 돌진 선택 (%s)" % [attack.display_name if attack else "없음"])
	if attack != CHARGE:
		return
	var hitbox: Hitbox = _boss.get_hitbox(CHARGE)
	var preview: Node3D = _boss.get_preview(CHARGE)
	await _frames(3)
	_check(_boss.state == Boss.State.TELEGRAPH, "예고 상태")
	_check(preview.visible and not hitbox.active, "예고: 범위 미리보기 ON, 히트박스 OFF")
	_check(_boss._body_material.emission_enabled, "예고: 몸 발광")
	# 히트박스가 켜지는 시점 측정 (공격 시작부터)
	var t: float = 3.0 / 60.0
	while not hitbox.active and t < 3.0:
		await physics_frame
		t += 1.0 / 60.0
	_check(absf(t - CHARGE.telegraph_time - CHARGE.active_start) < 0.04,
		"히트박스 ON 시점 %.2f초 (예고 %.1f + %.1f)" % [t, CHARGE.telegraph_time, CHARGE.active_start])
	_check(not preview.visible and _boss.state == Boss.State.ATTACK, "공격: 미리보기 OFF, ATTACK 상태")
	var start_pos: Vector3 = _boss.global_position
	while hitbox.active and t < 5.0:
		await physics_frame
		t += 1.0 / 60.0
	var on_time: float = t - CHARGE.telegraph_time - CHARGE.active_start
	_check(absf(on_time - (CHARGE.active_end - CHARGE.active_start)) < 0.04, "히트박스 ON 지속 %.2f초" % on_time)
	var lunge: float = _boss.global_position.distance_to(start_pos)
	_check(lunge > 10.0, "돌진 거리 %.1fm" % lunge)
	_check(is_equal_approx(_player.health.current_health, 100.0 - CHARGE.damage), "돌진에 맞음: 체력 %.0f (1회만)" % _player.health.current_health)
	await _frames(5)
	_check(_boss.state == Boss.State.RECOVERY, "후딜 상태")
	await _frames(int(CHARGE.recovery_time * 60.0) + 5)
	_check(_boss.state == Boss.State.IDLE, "후딜 끝 → IDLE")


func _test_charge_dodged() -> void:
	await _frames(int(CHARGE.cooldown * 60.0))
	_player.teleport(Transform3D(Basis.IDENTITY, _boss.global_position + _boss.get_forward() * 10.0))
	_player.health.setup(100.0)
	var attack: BossAttack = await _wait_attack_start(4.0)
	if attack != CHARGE:
		_check(false, "두 번째 돌진 대기 실패 (%s)" % [attack.display_name if attack else "없음"])
		return
	var hitbox: Hitbox = _boss.get_hitbox(CHARGE)
	while not hitbox.active:
		await physics_frame
	_player.health.invincible = true  # 회피 무적 프레임 대신
	var evaded: Array[int] = [0]
	_player.hurtbox.hit_evaded.connect(func(_d: float, _s: Node) -> void: evaded[0] += 1, CONNECT_ONE_SHOT)
	while hitbox.active:
		await physics_frame
	_player.health.invincible = false
	_check(is_equal_approx(_player.health.current_health, 100.0) and evaded[0] == 1, "무적 중엔 돌진 회피 (체력 %.0f)" % _player.health.current_health)
	await _wait_state(Boss.State.IDLE, 4.0)


func _test_shockwave() -> void:
	_player.health.setup(100.0)
	var got_shockwave: bool = false
	for i: int in 4:
		_player.teleport(Transform3D(Basis.IDENTITY, _boss.global_position + _boss.get_forward() * 4.0))
		var attack: BossAttack = await _wait_attack_start(5.0)
		if attack == SHOCKWAVE:
			got_shockwave = true
			break
		await _wait_state(Boss.State.IDLE, 5.0)
		_player.health.setup(100.0)
	_check(got_shockwave, "4m 거리 → 충격파 사용")
	if not got_shockwave:
		return
	_player.teleport(Transform3D(Basis.IDENTITY, _boss.global_position + Vector3(4.0, 2.0, 0.0)))  # 옆·위도 맞음 (구형)
	_player.health.setup(100.0)
	await _wait_state(Boss.State.RECOVERY, 3.0)
	_check(is_equal_approx(_player.health.current_health, 100.0 - SHOCKWAVE.damage), "충격파에 맞음: 체력 %.0f" % _player.health.current_health)
	await _wait_state(Boss.State.IDLE, 3.0)


func _test_stagger_groggy() -> void:
	# 예고 중에 경직 누적 → 패턴 끊고 그로기
	_player.teleport(Transform3D(Basis.IDENTITY, _boss.global_position + _boss.get_forward() * 10.0))
	await _wait_state(Boss.State.TELEGRAPH, 6.0)
	var body: Hurtbox = _boss.get_hurtboxes()[0]
	var hp0: float = _boss.health.current_health
	body.receive_hit(10.0, null, 40.0)
	body.receive_hit(10.0, null, 40.0)
	_check(_boss.state != Boss.State.GROGGY and is_equal_approx(_boss.stagger, 80.0), "경직 80/100 → 아직 그로기 아님")
	body.receive_hit(10.0, null, 40.0)
	_check(_boss.state == Boss.State.GROGGY, "경직 가득 → 그로기")
	var any_active: bool = false
	for a: BossAttack in _boss.attacks:
		any_active = any_active or _boss.get_hitbox(a).active or _boss.get_preview(a).visible
	_check(not any_active, "그로기: 진행 중 패턴 끊김 (히트박스·미리보기 OFF)")
	var hp1: float = _boss.health.current_health
	body.receive_hit(10.0, null, 0.0)
	_check(is_equal_approx(hp1 - _boss.health.current_health, 10.0 * _boss.groggy_damage_multiplier),
		"그로기 중 추가 피해 ×%.1f (%.0f)" % [_boss.groggy_damage_multiplier, hp1 - _boss.health.current_health])
	_check(is_equal_approx(hp0 - hp1, 30.0), "평소 피해 그대로 (30)")
	await _frames(int(_boss.groggy_time * 60.0) + 3)
	_check(_boss.state != Boss.State.GROGGY and _boss.stagger == 0.0, "%.0f초 후 그로기 해제, 경직 0" % _boss.groggy_time)


func _test_weakpoint_and_numbers() -> void:
	var weak: Hurtbox = _boss.get_hurtboxes()[1]
	_check(weak.is_weakpoint, "두 번째 허트박스 = 약점")
	var before_labels: int = _count_numbers()
	var hp: float = _boss.health.current_health
	var dealt: float = weak.receive_hit(10.0, null, 0.0)
	_check(is_equal_approx(dealt, 20.0) and is_equal_approx(hp - _boss.health.current_health, 20.0), "약점 피해 ×2 (%.0f)" % dealt)
	await process_frame
	_check(_count_numbers() == before_labels + 1, "데미지 숫자 표시")
	var label: DamageNumber = _last_number()
	_check(label != null and label.text == "20" and label.modulate.r > 0.9 and label.modulate.b < 0.5, "약점 숫자는 노란색 '20'")
	await _frames(70)
	_check(_count_numbers() == before_labels, "숫자는 0.8초 후 사라짐")


func _test_phase_and_death() -> void:
	var body: Hurtbox = _boss.get_hurtboxes()[0]
	var to_half: float = _boss.health.current_health - _boss.max_health * 0.5 + 1.0
	body.receive_hit(to_half, null, 0.0)
	_check(_boss.phase == 2 and _phases == [2], "체력 50% 이하 → 페이즈 2")
	body.receive_hit(9999.0, null, 0.0)
	_check(_boss.state == Boss.State.DEAD and _died, "사망 → DEAD + died 시그널")
	_check(not _boss.is_in_group(&"lockable"), "사망 → 록온 대상에서 제외")
	var st: Boss.State = _boss.state
	await _frames(30)
	_check(_boss.state == st and _started.size() > 0, "사망 후 행동 없음")


# --- 유틸 ---------------------------------------------------------------------------
func _wait_attack_start(timeout: float) -> BossAttack:
	var n: int = _started.size()
	var t: float = 0.0
	while _started.size() == n and t < timeout:
		await physics_frame
		t += 1.0 / 60.0
	return _started.back() if _started.size() > n else null


func _wait_state(s: Boss.State, timeout: float) -> void:
	var t: float = 0.0
	while _boss.state != s and t < timeout:
		await physics_frame
		t += 1.0 / 60.0


func _count_numbers() -> int:
	var n: int = 0
	for c: Node in root.get_children():
		if c is DamageNumber and not c.is_queued_for_deletion():
			n += 1
	return n


func _last_number() -> DamageNumber:
	var last: DamageNumber = null
	for c: Node in root.get_children():
		if c is DamageNumber:
			last = c as DamageNumber
	return last


func _frames(n: int) -> void:
	for i: int in n:
		await physics_frame
	await process_frame


func _check(cond: bool, label: String) -> void:
	if cond:
		print("[test_boss] OK   ", label)
	else:
		_fails += 1
		push_error("[test_boss] FAIL " + label)
