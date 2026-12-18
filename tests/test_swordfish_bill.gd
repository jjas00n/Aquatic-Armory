extends SceneTree
## 헤드리스 검증: 황새치 부리 (P6 + DESIGN 4-1 칼춤 후퇴).
##   베기 3연타 연계 · 1회 판정 · 경직 누적 · 회피 캔슬 구간 · 돌진 베기 속도 보너스
##   회전 후퇴(입력 창·무적·6m·록온 반대쪽) → 역류 찌르기(입력 창·8m·피해) · 약점 우선 1회 판정
## 실행: godot --headless --fixed-fps 60 --path . --script res://tests/test_swordfish_bill.gd

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const BOSS_SCENE: PackedScene = preload("res://scenes/bosses/sandbag/sandbag_boss.tscn")
const DT: float = 1.0 / 60.0

var _fails: int = 0
var _player: Creature
var _boss: Boss
var _bill: SwordfishBill
var _hits: Array[float] = []


func _initialize() -> void:
	_boss = BOSS_SCENE.instantiate() as Boss
	root.add_child(_boss)
	_player = PLAYER_SCENE.instantiate() as Creature
	root.add_child(_player)
	await process_frame
	await _frames(2)
	_boss.set_physics_process(false)  # 보스 AI 정지 (맞기만)
	_bill = _player.weapon as SwordfishBill
	_check(_bill != null, "황새치 무기 = SwordfishBill")
	if _bill == null:
		quit(1)
		return
	_bill.hit_stop_enabled = false
	_bill.hit_landed.connect(func(_hb: Hurtbox, dealt: float) -> void: _hits.append(dealt))

	_test_setup()
	await _test_slash_combo()
	await _test_dodge_cancel_window()
	await _test_back_outside_window()
	await _test_retreat_and_lunge()
	await _test_lunge_window_too_early()
	await _test_retreat_away_from_focus()
	await _test_dash_slash()
	await _test_weakpoint_once()

	print("[test_swordfish_bill] %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(_fails)


func _test_setup() -> void:
	var names: Array[StringName] = [&"move_slash_1", &"move_slash_2", &"move_slash_3",
		&"move_dash_slash", &"move_helix_retreat", &"move_riptide_lunge"]
	var anim: AnimationPlayer = _bill.get_node(^"AnimationPlayer") as AnimationPlayer
	var all: bool = true
	for n: StringName in names:
		all = all and anim.has_animation(n)
	_check(all, "동작 애니메이션 6개 자동 생성")
	var hb: Hitbox = _bill.get_node(^"SlashHitbox") as Hitbox
	_check(hb.get_collision_layer_value(4) and hb.get_collision_mask_value(6) and not hb.active,
		"베기 히트박스: 레이어 4 → 마스크 6, 꺼짐")
	_check(hb.source == _player, "히트박스 출처 = 플레이어")


# 보스 정면 3.6m, 보스를 바라봄
func _reset(dist: float = 3.6, behind: bool = false) -> void:
	_bill.cancel()
	_bill.focus_getter = Callable()
	var dir: Vector3 = -_boss.get_forward() if behind else _boss.get_forward()
	var pos: Vector3 = _boss.global_position + dir * dist
	_player.teleport(Transform3D(Basis.looking_at(_boss.global_position - pos, Vector3.UP), pos))
	_player.stamina.set_current(100.0)
	_boss.health.setup(_boss.max_health)
	_boss.stagger = 0.0
	_hits.clear()
	await _frames(30)  # 콤보 창 만료


func _test_slash_combo() -> void:
	await _reset()
	_check(_bill.try_attack(), "베기 1 시작")
	_check(_bill.current_move == _bill.slashes[0], "현재 동작 = 베기 1")
	_check(is_equal_approx(_player.stamina.current, 88.0), "베기 스태미나 12 (%.1f)" % _player.stamina.current)
	_check(not _bill.try_attack(), "히트 판정 전엔 다음 타 안 나감")
	await _wait(func() -> bool: return _bill.move_time >= _bill.slashes[0].chain_start)
	_check(_hits.size() == 1 and is_equal_approx(_hits[0], 15.0), "베기 1: 1회 판정, 피해 15 (%s)" % [_hits])
	_check(_bill.try_attack() and _bill.current_move == _bill.slashes[1], "연계 구간에서 베기 2")
	await _wait(func() -> bool: return _bill.move_time >= _bill.slashes[1].chain_start)
	_check(_bill.try_attack() and _bill.current_move == _bill.slashes[2], "베기 3")
	await _wait(func() -> bool: return _bill.move_time >= _bill.slashes[2].active_end + 0.05)
	_check(not _bill.try_attack(), "3타 뒤 4타 없음")
	_check(_hits.size() == 3, "3연타 = 3회 명중 (%d)" % _hits.size())
	_check(is_equal_approx(_boss.stagger, 12.0 + 12.0 + 25.0), "보스 경직 누적 49 (%.1f)" % _boss.stagger)
	await _wait(func() -> bool: return not _bill.is_busy())
	# 콤보 창(0.4초) 안에서 다시 누르면 처음부터
	_check(_bill.try_attack() and _bill.current_move == _bill.slashes[0], "3타 뒤엔 베기 1부터")
	# 1타 끝나고 콤보 창 안에서 → 2타
	await _wait(func() -> bool: return not _bill.is_busy())
	await _frames(6)
	_check(_bill.try_attack() and _bill.current_move == _bill.slashes[1], "동작 끝 + 0.1초(콤보 창 안) → 베기 2")


func _test_dodge_cancel_window() -> void:
	await _reset()
	_bill.try_attack()
	await _frames(4)
	_check(not _bill.can_dodge_cancel(), "베기 초반: 회피 캔슬 불가")
	await _wait(func() -> bool: return _bill.move_time >= _bill.slashes[0].dodge_cancel_start)
	_check(_bill.can_dodge_cancel(), "베기 후반: 회피 캔슬 가능")


func _test_back_outside_window() -> void:
	await _reset()
	_check(not _bill.try_back(), "베기 없이 S = 후퇴 아님 (후진 수영)")
	_bill.try_attack()
	await _frames(3)
	_check(not _bill.try_back(), "히트 판정 끝나기 전 S = 후퇴 아님")
	await _wait(func() -> bool: return not _bill.is_busy())
	await _frames(int(_bill.retreat_window / DT) + 2)
	_check(not _bill.try_back(), "후퇴 창(0.35초) 지나면 S = 후퇴 아님")


func _test_retreat_and_lunge() -> void:
	await _reset()
	_bill.try_attack()
	await _wait(func() -> bool: return _bill.move_time >= _bill.slashes[0].active_end)
	await _frames(1)
	var start: Vector3 = _player.global_position
	var back_dir: Vector3 = _player.global_basis.z
	_check(_bill.try_back() and _bill.current_move == _bill.helix_retreat, "베기 직후 S → 회전 후퇴")
	_check(is_equal_approx(_player.stamina.current, 100.0 - 12.0 - 20.0), "후퇴 스태미나 20 (%.1f)" % _player.stamina.current)
	var saw_iframes: bool = false
	var iframes_early: bool = false
	var spun: float = 0.0
	while _bill.move_time < _bill.helix_retreat.move_time:
		await physics_frame
		if _player.health.invincible:
			saw_iframes = true
			if _bill.move_time < 0.04:
				iframes_early = true
		spun = maxf(spun, _player.model.rotation.y)
	_check(saw_iframes and not iframes_early, "후퇴 무적 (0.05초부터)")
	_check(spun > PI, "몸 메시 스핀 (%.2f rad)" % spun)
	await _frames(2)
	var moved: Vector3 = _player.global_position - start
	_check(absf(moved.dot(back_dir) - 6.0) < 0.6, "뒤로 약 6m (%.2f)" % moved.dot(back_dir))
	_check(not _player.health.invincible, "무적 0.3초에 끝")
	var lunge_start: Vector3 = _player.global_position
	_check(_bill.try_attack() and _bill.current_move == _bill.riptide_lunge, "후퇴 끝 무렵 공격 → 역류 찌르기")
	_check(is_equal_approx(_player.stamina.current, 100.0 - 12.0 - 20.0 - 25.0), "찌르기 스태미나 25")
	await _wait(func() -> bool: return _bill.move_time >= _bill.riptide_lunge.active_end + DT)
	var expected: float = 15.0 * 1.8 * (1.0 + clampf((8.0 / 0.25) / _player.data.dash_speed, 0.0, 1.5) * 0.3)
	_check(_hits.size() == 2 and absf(_hits[1] - expected) < 0.5,
		"찌르기 피해 ≈ %.1f (%s)" % [expected, _hits])
	var advanced: float = (_player.global_position - lunge_start).dot(-back_dir)
	_check(advanced > 5.0, "앞으로 파고듦 (%.2fm, 보스 몸에 막힘 포함)" % advanced)
	_check(not _bill.can_dodge_cancel(), "찌르기 후딜: 회피 캔슬 불가 (빗나가면 틈)")


func _test_lunge_window_too_early() -> void:
	await _reset()
	_bill.try_attack()
	await _wait(func() -> bool: return _bill.move_time >= _bill.slashes[0].active_end)
	_bill.try_back()
	await _frames(6)  # 0.1초
	_check(not _bill.try_attack(), "후퇴 0.1초: 찌르기 아직 불가")
	_check(not _bill.can_dodge_cancel(), "후퇴 중 회피 캔슬 불가")
	_check(not _player.motor.can_dash(), "후퇴 중 대시 불가")
	await _wait(func() -> bool: return not _bill.is_busy())
	await _frames(int(_bill.lunge_window_after / DT) + 2)
	_check(not _bill.try_attack() or _bill.current_move != _bill.riptide_lunge, "찌르기 창 지나면 찌르기 아님")


func _test_retreat_away_from_focus() -> void:
	await _reset()
	# 몸은 옆을 보지만 록온 지점(보스) 반대쪽으로 빠져야 함
	_player.teleport(Transform3D(Basis.from_euler(Vector3(0.0, PI * 0.5, 0.0)), _player.global_position))
	var focus: Vector3 = _boss.global_position
	_bill.focus_getter = func() -> Variant: return focus
	_bill.try_attack()
	await _wait(func() -> bool: return _bill.move_time >= _bill.slashes[0].active_end)
	var start: Vector3 = _player.global_position
	_bill.try_back()
	await _wait(func() -> bool: return _bill.move_time >= _bill.helix_retreat.move_time + DT)
	var away: Vector3 = focus.direction_to(start)
	var moved: Vector3 = _player.global_position - start
	_check(moved.normalized().dot(away) > 0.9, "록온 중 후퇴 = 대상 반대쪽 (dot %.2f)" % moved.normalized().dot(away))


func _test_dash_slash() -> void:
	await _reset(9.0)
	var start: Vector3 = _player.global_position
	_check(_bill.try_special() and _bill.current_move == _bill.dash_slash, "Q 돌진 베기")
	_check(is_equal_approx(_player.stamina.current, 70.0), "돌진 베기 스태미나 30")
	await _wait(func() -> bool: return not _bill.is_busy())
	var expected: float = 15.0 * 1.5 * (1.0 + clampf((7.0 / 0.38) / _player.data.dash_speed, 0.0, 1.5) * 0.4)
	_check(_hits.size() == 1 and absf(_hits[0] - expected) < 0.5, "돌진 베기 피해 ≈ %.1f (%s)" % [expected, _hits])
	_check(_player.global_position.distance_to(start) > 4.0, "앞으로 돌진 (%.2fm)" % _player.global_position.distance_to(start))


func _test_weakpoint_once() -> void:
	# 보스 등 뒤: 베기가 몸통·약점 둘 다 겹침 → 약점 ×2로 1회만
	await _reset(4.2, true)
	# 약점 높이에 맞춤 (보스 등 위쪽 1.1m)
	var xf: Transform3D = _player.global_transform
	xf.origin += Vector3.UP * 1.1
	_player.teleport(xf)
	_bill.try_attack()
	await _wait(func() -> bool: return not _bill.is_busy())
	_check(_hits.size() == 1, "몸통+약점 겹쳐도 1회 판정 (%d)" % _hits.size())
	_check(_hits.size() == 1 and is_equal_approx(_hits[0], 30.0), "약점 우선 ×2 = 30 (%s)" % [_hits])


# --- 유틸 ----------------------------------------------------------------------------

func _frames(n: int) -> void:
	for i: int in n:
		await physics_frame


func _wait(cond: Callable, max_time: float = 3.0) -> void:
	var t: float = 0.0
	while not cond.call() and t < max_time:
		await physics_frame
		t += DT
	if t >= max_time:
		_check(false, "시간 초과 대기")


func _check(ok: bool, label: String) -> void:
	if ok:
		print("  ok   ", label)
	else:
		_fails += 1
		print("  FAIL ", label)
