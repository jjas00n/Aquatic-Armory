extends SceneTree
## 헤드리스 검증: B1 작살 어부 1페이즈 (DESIGN 7장).
##   작살 3연찌르기 (3구간 타이밍·마지막 타 강함) · 작살 던지기 (조준선·직선 비행·명중) → 작살 뽑기 자동 연결
##   (돌아오는 경로 판정·손으로 회수) · 옆구리 휘두르기 (각도 조건) · 바위에 꽂힘 → 뽑기 실패 큰 틈 · 산소통 약점 (×1.5, 경직 ×2) · 끊김/재시작
## 실행: godot --headless --fixed-fps 60 --path . --script res://tests/test_harpoon_diver.gd

const ARENA_SCENE: PackedScene = preload("res://scenes/arenas/shallow_bay.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const BOSS_SCENE: PackedScene = preload("res://scenes/bosses/harpoon_diver/harpoon_diver.tscn")
const THRUST: BossAttack = preload("res://data/bosses/harpoon_diver/thrust_combo.tres")
const THROW: BossAttack = preload("res://data/bosses/harpoon_diver/harpoon_throw.tres")
const PULL: BossAttack = preload("res://data/bosses/harpoon_diver/harpoon_pull.tres")
const SWIPE: BossAttack = preload("res://data/bosses/harpoon_diver/side_swipe.tres")
const DT: float = 1.0 / 60.0

var _fails: int = 0
var _arena: Arena
var _player: Creature
var _boss: Boss
var _rig: HarpoonRig
var _started: Array[BossAttack] = []
var _player_hits: Array[float] = []


func _initialize() -> void:
	_arena = ARENA_SCENE.instantiate() as Arena
	root.add_child(_arena)
	_player = PLAYER_SCENE.instantiate() as Creature
	root.add_child(_player)
	_boss = BOSS_SCENE.instantiate() as Boss
	_boss.rng_seed = 7
	root.add_child(_boss)
	await process_frame
	await _frames(2)
	_player.data.hit_stop_on_hurt = 0.0
	_rig = _boss.get_node(^"Attacks/Harpoon") as HarpoonRig
	_boss.attack_started.connect(func(a: BossAttack) -> void: _started.append(a))
	_player.health.damaged.connect(func(amount: float, _s: Node) -> void: _player_hits.append(amount))

	_test_setup()
	await _test_thrust_combo()
	await _test_side_swipe()
	await _test_throw_and_pull()
	await _test_pull_hits_from_behind()
	await _test_stuck_in_rock()
	await _test_weakpoint()
	await _test_interrupt_and_reset()

	print("[test_harpoon_diver] %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(_fails)


func _test_setup() -> void:
	_check(_boss.display_name == "작살 어부", "보스 이름")
	for n: StringName in [&"attack_Thrust", &"attack_harpoon_throw", &"attack_harpoon_pull"]:
		_check(_boss.anim.has_animation(n), "애니메이션 %s (follow_up 포함 자동 생성)" % n)
	_check(not PULL.is_usable(20.0, 1), "작살 뽑기는 단독 선택 안 됨")
	_check(THRUST.is_usable(8.0, 1) and not THRUST.is_usable(8.5, 1), "3연찌르기 = 근거리 8m 이하")
	_check(THROW.is_usable(8.5, 1) and not THROW.is_usable(7.9, 1), "던지기 = 원거리 8m 초과")
	_check(_rig.harpoon_state == HarpoonRig.HarpoonState.HELD, "작살 손에 듦")
	var weak: Hurtbox = _boss.get_node(^"TankHurtbox") as Hurtbox
	_check(weak.is_weakpoint and is_equal_approx(weak.damage_multiplier, 1.5) and is_equal_approx(weak.stagger_multiplier, 2.0),
		"산소통 약점 ×1.5 · 경직 ×2")


## 보스 정면 dist m에 플레이어 (보스는 -Z를 봄)
func _place(dist: float, boss_pos: Vector3 = Vector3(0, -9, 0)) -> void:
	_boss.reset_fight()
	_boss.global_transform = Transform3D(Basis.IDENTITY, boss_pos)
	_boss._sync_angles()
	var p: Vector3 = boss_pos + Vector3(0, 0, -dist)
	_player.revive(Transform3D(Basis.looking_at(boss_pos - p, Vector3.UP), p))
	_player.health.setup(9999.0)
	_started.clear()
	_player_hits.clear()
	await _frames(2)


func _test_thrust_combo() -> void:
	await _place(4.0)
	_player.health.invincible = true  # 넉백으로 밀려나지 않게 — 판정 타이밍만 잼
	await _wait(func() -> bool: return _started.has(THRUST), 4.0)
	_check(_started.size() > 0 and _started[0] == THRUST, "근거리 → 3연찌르기")
	var hb: Hitbox = _boss.get_hitbox(THRUST)
	var edges: Array[float] = []
	var dmg: Array[float] = []
	var was: bool = false
	var t: float = 0.0
	while t < THRUST.get_total_time() + 0.1:
		await physics_frame
		t += DT
		if hb.active and not was:
			edges.append(t)
			dmg.append(hb.damage)
		was = hb.active
	_check(edges.size() == 3, "판정 3번 (%d)" % edges.size())
	if edges.size() == 3:
		_check(absf(edges[0] - 0.6) < 0.05 and absf(edges[1] - 0.95) < 0.05 and absf(edges[2] - 1.8) < 0.05,
			"타이밍 0.6 / 0.95 / 1.8초 (%.2f / %.2f / %.2f) — 3타째 0.5초 딜레이" % [edges[0], edges[1], edges[2]])
		_check(is_equal_approx(dmg[0], 14.0) and is_equal_approx(dmg[2], 14.0 * 1.6), "마지막 타 강함 (%s)" % [dmg])
	_player.health.invincible = false
	# 실제로 맞으면 피해 + 경직
	await _place(4.0)
	await _wait(func() -> bool: return _player_hits.size() > 0, 4.0)
	_check(_player_hits.size() > 0 and is_equal_approx(_player_hits[0], 14.0), "찌르기 명중 14")
	_check(_player.motor.is_stunned(), "맞으면 경직")


func _test_side_swipe() -> void:
	_check(SWIPE.is_usable(3.0, 1, 90.0) and not SWIPE.is_usable(3.0, 1, 10.0) and not SWIPE.is_usable(3.0, 1, 170.0),
		"휘두르기 = 옆구리(50~140도)만")
	_check(not SWIPE.is_usable(7.0, 1, 90.0), "휘두르기 = 5.5m 이내")
	_check(THRUST.is_usable(4.0, 1, 30.0) and not THRUST.is_usable(4.0, 1, 90.0), "3연찌르기 = 정면(60도 이내)")
	# 보스가 몸을 못 돌리게 하고 옆구리(오른쪽 3m)에 붙음
	var rate: float = _boss.turn_rate
	_boss.turn_rate = 0.0
	await _place(3.0)
	var side: Vector3 = _boss.global_position + _boss.global_basis.x * 3.0
	_player.teleport(Transform3D(Basis.looking_at(_boss.global_position - side, Vector3.UP), side))
	await _wait(func() -> bool: return not _started.is_empty(), 4.0)
	_check(_started.size() > 0 and _started[0] == SWIPE, "옆구리에 붙으면 휘두르기 (%s)" % [_started[0].display_name if _started.size() > 0 else "없음"])
	await _frames(2)
	_check(_boss.get_preview(SWIPE).visible, "예고: 양옆 범위 표시")
	await _wait(func() -> bool: return _player_hits.size() > 0, 2.0)
	_check(_player_hits.size() > 0 and is_equal_approx(_player_hits[0], 12.0), "휘두르기 명중 12")
	var out: Vector3 = (_player.global_position - _boss.global_position).normalized()
	_check(_player.velocity.dot(out) > 5.0, "옆으로 밀려남 (%.1f m/s)" % _player.velocity.dot(out))
	# 왼쪽도
	await _place(3.0)
	side = _boss.global_position - _boss.global_basis.x * 3.0
	_player.teleport(Transform3D(Basis.looking_at(_boss.global_position - side, Vector3.UP), side))
	await _wait(func() -> bool: return _player_hits.size() > 0, 4.0)
	_check(_started.size() > 0 and _started[0] == SWIPE and _player_hits.size() > 0, "왼쪽 옆구리도 휘두르기 명중")
	_boss.turn_rate = rate


func _test_throw_and_pull() -> void:
	await _place(16.0)
	await _wait(func() -> bool: return _started.has(THROW), 4.0)
	_check(_started.size() > 0 and _started[0] == THROW, "원거리 → 작살 던지기")
	await _frames(10)
	_check(_rig.aim_line.visible, "예고: 붉은 조준선")
	await _wait(func() -> bool: return _rig.harpoon_state != HarpoonRig.HarpoonState.HELD, 2.0)
	_check(not _rig.aim_line.visible and _rig.harpoon_state == HarpoonRig.HarpoonState.FLYING, "발사")
	await _wait(func() -> bool: return _player_hits.size() > 0, 1.5)
	_check(_player_hits.size() > 0 and is_equal_approx(_player_hits[0], 22.0), "작살 명중 22 (%s)" % [_player_hits])
	await _wait(func() -> bool: return _started.has(PULL), 2.0)
	_check(_started.has(PULL), "던지기 → 작살 뽑기 자동 연결")
	await _wait(func() -> bool: return _rig.harpoon_state == HarpoonRig.HarpoonState.HELD, 3.0)
	_check(_rig.harpoon_state == HarpoonRig.HarpoonState.HELD and not _rig.rope.visible, "작살 회수 → 손에")
	await _wait(func() -> bool: return _boss.state == Boss.State.RECOVERY, 2.0)
	var t: float = 0.0
	while _boss.state == Boss.State.RECOVERY and t < 4.0:
		await physics_frame
		t += DT
	_check(absf(t - PULL.recovery_time) < 0.1, "회수 후 후딜 1.2초 (%.2f)" % t)


func _test_pull_hits_from_behind() -> void:
	# 던질 땐 옆으로 비켜 있다가, 뽑기 직전 작살과 보스 사이 직선에 들어감
	await _place(16.0)
	await _wait(func() -> bool: return _rig.harpoon_state == HarpoonRig.HarpoonState.FLYING, 4.0)
	var side: Transform3D = _player.global_transform
	side.origin += Vector3(6, 0, 0)
	_player.teleport(side)
	await _wait(func() -> bool: return _started.has(PULL), 3.0)
	var harpoon_pos: Vector3 = _rig.get_harpoon_position()
	var mid: Vector3 = _boss.global_position.lerp(harpoon_pos, 0.5)
	_player.teleport(Transform3D(_player.global_basis, mid))
	_player_hits.clear()
	await _wait(func() -> bool: return _rig.harpoon_state == HarpoonRig.HarpoonState.HELD, 3.0)
	_check(_player_hits.size() == 1 and is_equal_approx(_player_hits[0], 18.0),
		"돌아오는 작살이 경로에서 판정 18 (%s)" % [_player_hits])


func _test_stuck_in_rock() -> void:
	# Rock1 (8, -17, -6) 너머에 플레이어 → 작살이 바위에 꽂힘
	await _place(26.0, Vector3(8, -17, 10))
	await _wait(func() -> bool: return _rig.harpoon_state == HarpoonRig.HarpoonState.FLYING, 4.0)
	await _wait(func() -> bool: return _rig.harpoon_state != HarpoonRig.HarpoonState.FLYING, 2.0)
	_check(_rig.harpoon_state == HarpoonRig.HarpoonState.STUCK, "바위가 작살을 막음 (꽂힘)")
	_check(_player_hits.is_empty(), "바위 뒤 플레이어는 안 맞음")
	await _wait(func() -> bool: return _boss.state == Boss.State.RECOVERY and _boss.current_attack == PULL, 4.0)
	_check(_rig.harpoon_state == HarpoonRig.HarpoonState.STRUGGLE, "뽑기 실패 → 버둥")
	var t: float = 0.0
	while _boss.state == Boss.State.RECOVERY and t < 6.0:
		await physics_frame
		t += DT
	var expected: float = PULL.recovery_time + _rig.stuck_struggle_time
	_check(absf(t - expected) < 0.15, "큰 틈: 후딜 %.1f초 (%.2f)" % [expected, t])
	await _wait(func() -> bool: return _rig.harpoon_state == HarpoonRig.HarpoonState.HELD, 3.0)
	_check(_rig.harpoon_state == HarpoonRig.HarpoonState.HELD, "버둥 끝 → 작살 빠져서 회수")


func _test_weakpoint() -> void:
	await _place(20.0)
	_boss.set_physics_process(false)
	var weak: Hurtbox = _boss.get_node(^"TankHurtbox") as Hurtbox
	var before: float = _boss.health.current_health
	weak.receive_hit(10.0, _player, 10.0)
	_check(is_equal_approx(before - _boss.health.current_health, 15.0), "산소통 피해 ×1.5 (%.1f)" % (before - _boss.health.current_health))
	_check(is_equal_approx(_boss.stagger, 20.0), "산소통 경직치 ×2 (%.1f)" % _boss.stagger)
	var body: Hurtbox = _boss.get_node(^"Hurtbox") as Hurtbox
	body.receive_hit(10.0, _player, 10.0)
	_check(is_equal_approx(_boss.stagger, 30.0), "몸통 경직치 ×1")
	_boss.set_physics_process(true)


func _test_interrupt_and_reset() -> void:
	await _place(16.0)
	await _wait(func() -> bool: return _rig.harpoon_state == HarpoonRig.HarpoonState.FLYING, 4.0)
	_boss.add_stagger(999.0)
	_check(_boss.state == Boss.State.GROGGY and _rig.harpoon_state == HarpoonRig.HarpoonState.HELD,
		"그로기로 끊기면 작살 손으로")
	await _place(16.0)
	await _wait(func() -> bool: return _rig.harpoon_state == HarpoonRig.HarpoonState.FLYING, 4.0)
	_boss.reset_fight()
	_check(_rig.harpoon_state == HarpoonRig.HarpoonState.HELD and not _rig.aim_line.visible, "재시작: 작살 리셋")


# --- 유틸 ----------------------------------------------------------------------------

func _frames(n: int) -> void:
	for i: int in n:
		await physics_frame


func _wait(cond: Callable, max_time: float = 3.0) -> void:
	var t: float = 0.0
	while not cond.call() and t < max_time:
		await physics_frame
		t += DT


func _check(ok: bool, label: String) -> void:
	if ok:
		print("  ok   ", label)
	else:
		_fails += 1
		print("  FAIL ", label)
