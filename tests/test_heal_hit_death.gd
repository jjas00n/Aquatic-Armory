extends SceneTree
## 헤드리스 검증: P7 회복 · 피격(경직·넉백·히트스톱·슈퍼아머) · 사망 → 결과 화면 → 즉시 재시작 · 처치.
## main.tscn(아레나 + 플레이어 + 작살 어부 + BossFight)을 그대로 띄워서 확인.
## 실행: godot --headless --fixed-fps 60 --path . --script res://tests/test_heal_hit_death.gd

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const DT: float = 1.0 / 60.0

var _fails: int = 0
var _main: Node
var _player: Creature
var _boss: Boss
var _fight: BossFight
var _screen: ResultScreen
var _hurt_stop: float = 0.0


func _initialize() -> void:
	_main = MAIN_SCENE.instantiate()
	root.add_child(_main)
	current_scene = _main
	await process_frame
	await _frames(2)
	_player = _main.get_node(^"Player") as Creature
	_boss = _main.get_node(^"HarpoonDiver") as Boss
	_fight = _main.get_node(^"BossFight") as BossFight
	_screen = _main.get_node(^"ResultScreen") as ResultScreen
	_boss.set_physics_process(false)  # 보스 AI 정지 (직접 때리고 죽임)
	(_player.weapon as WeaponBase).hit_stop_enabled = false
	# 헤드리스는 프레임이 실제 시간보다 빨리 돌아서 히트스톱(실제 시간)이 길게 걸림 → 따로 확인
	_hurt_stop = _player.data.hit_stop_on_hurt
	_player.data.hit_stop_on_hurt = 0.0

	await _test_spawn()
	await _test_heal()
	await _test_heal_interrupt()
	await _test_hit_stun()
	await _test_super_armor_and_iframes()
	await _test_death_and_restart()
	await _test_auto_restart()
	await _test_victory()
	await _test_hurt_hit_stop()

	HitStop.reset()
	print("[test_heal_hit_death] %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(_fails)


func _test_spawn() -> void:
	var spawn: Vector3 = (_main.get_node(^"Arena") as Arena).get_spawn_transform().origin
	_check(_player.global_position.distance_to(spawn) < 0.5, "시작: 아레나 입구")
	_check(_player.heal.charges == 3 and _player.heal.max_charges == 3, "회복 3회")
	_check(not _screen.visible, "결과 화면 숨김")


func _test_heal() -> void:
	_check(not _player.heal.try_start(), "체력 가득이면 회복 안 함")
	_player.health.take_damage(50.0)
	_check(_player.heal.try_start(), "회복 시작")
	_check(_player.heal.charges == 2, "횟수 1 소모")
	_check(is_equal_approx(_player.motor.speed_multiplier, 0.5), "시전 중 이동 50%")
	_check(not _player.weapon.try_attack(), "시전 중 공격 불가")
	Input.action_press(&"swim_forward")
	await _frames(40)
	var speed: float = _player.velocity.length()
	Input.action_release(&"swim_forward")
	_check(speed <= _player.data.max_speed * 0.5 + 0.1 and speed > 1.0, "시전 중 느리게 헤엄 (%.1f m/s)" % speed)
	await _wait(func() -> bool: return not _player.heal.is_casting())
	_check(is_equal_approx(_player.health.current_health, 90.0), "1초 후 40%% 회복 50 → %.0f" % _player.health.current_health)
	_check(is_equal_approx(_player.motor.speed_multiplier, 1.0), "시전 끝 → 속도 복구")


func _test_heal_interrupt() -> void:
	_player.health.take_damage(40.0)  # 50
	_check(_player.heal.try_start(), "회복 시작 (2번째)")
	await _frames(30)
	_player.hurtbox.receive_hit(10.0, _boss, 20.0)
	_check(not _player.heal.is_casting(), "시전 중 맞으면 끊김")
	await _frames(70)
	_check(is_equal_approx(_player.health.current_health, 40.0), "끊기면 회복 없음 (%.0f)" % _player.health.current_health)
	_check(_player.heal.charges == 1, "끊겨도 횟수는 소모 (%d)" % _player.heal.charges)
	_check(_player.heal.try_start(), "마지막 회복")
	await _wait(func() -> bool: return not _player.heal.is_casting())
	_player.health.take_damage(10.0)
	_check(_player.heal.charges == 0 and not _player.heal.try_start(), "횟수 0이면 회복 불가")


func _test_hit_stun() -> void:
	await _restart_now()
	_check(_player.weapon.try_attack(), "베기 시작")
	await _frames(2)
	var before: float = _player.health.current_health
	_player.hurtbox.receive_hit(15.0, _boss, 20.0)
	_check(is_equal_approx(_player.health.current_health, before - 15.0), "피해 15")
	_check(_player.motor.is_stunned(), "경직")
	_check(not _player.weapon.is_busy(), "맞으면 공격 끊김")
	var away: Vector3 = _boss.global_position.direction_to(_player.global_position)
	_check(_player.velocity.normalized().dot(away) > 0.95 and absf(_player.velocity.length() - 8.0) < 0.1,
		"보스 반대쪽으로 넉백 8m/s (%.1f)" % _player.velocity.length())
	_check(not _player.weapon.try_attack() and not _player.motor.can_dodge() and not _player.heal.try_start(),
		"경직 중 공격·회피·회복 불가")
	await _frames(int(_player.data.hitstun_time / DT) + 1)
	_check(not _player.motor.is_stunned(), "0.3초 뒤 경직 풀림")
	_player.hurtbox.receive_hit(5.0, _boss, 0.0)
	_check(not _player.motor.is_stunned(), "경직치 0 공격은 경직 없음")


func _test_super_armor_and_iframes() -> void:
	await _restart_now()
	var slash: WeaponMove = (_player.weapon as SwordfishBill).slashes[0]
	slash.super_armor = true
	_player.weapon.try_attack()
	await _frames(2)
	_player.hurtbox.receive_hit(10.0, _boss, 30.0)
	_check(not _player.motor.is_stunned() and _player.weapon.is_busy(), "슈퍼아머: 피해만, 경직·끊김 없음")
	_check(is_equal_approx(_player.health.current_health, 90.0), "슈퍼아머도 피해는 받음")
	slash.super_armor = false
	await _frames(40)
	_player.motor.grant_iframes(0.2)
	_player.hurtbox.receive_hit(10.0, _boss, 30.0)
	_check(not _player.motor.is_stunned() and is_equal_approx(_player.health.current_health, 90.0), "무적이면 피해·경직 없음")


func _test_death_and_restart() -> void:
	await _restart_now()
	_boss.health.take_damage(150.0)
	_player.health.take_damage(999.0)
	_check(_player.is_dead() and _fight.state == BossFight.State.ENDING, "사망 → 슬로모 단계")
	_check(is_equal_approx(Engine.time_scale, _fight.death_slowmo_scale), "슬로모 time_scale %.2f" % Engine.time_scale)
	_check(not _screen.visible, "슬로모 동안 화면은 아직")
	await _wait(func() -> bool: return _fight.state == BossFight.State.DEFEAT, 3.0)
	_check(_screen.visible and _screen.title_label.text == _fight.defeat_text, "사망 화면 표시")
	_check(is_equal_approx(Engine.time_scale, 1.0), "화면 뜨면 정상 속도")
	_player.global_position += Vector3(3, 0, 0)
	Input.action_press(&"heal")
	await process_frame
	await process_frame
	Input.action_release(&"heal")
	_check(_fight.state == BossFight.State.FIGHTING and not _screen.visible, "R → 즉시 재시작")
	_check_reset("R 재시작")


func _test_auto_restart() -> void:
	_player.health.take_damage(999.0)
	var frames: int = 0
	while _fight.state != BossFight.State.FIGHTING and frames < 400:
		await process_frame
		frames += 1
	var secs: float = frames * DT
	_check(_fight.state == BossFight.State.FIGHTING, "자동 재시작 (%.1f초)" % secs)
	_check(secs <= _fight.death_slowmo_time + _fight.auto_restart_time + 0.3, "사망 후 3초 안 재도전")
	_check_reset("자동 재시작")


func _test_victory() -> void:
	_boss.health.take_damage(9999.0)
	_check(_boss.is_dead() and _fight.state == BossFight.State.ENDING, "보스 처치 → 슬로모")
	await _wait(func() -> bool: return _fight.state == BossFight.State.VICTORY, 3.0)
	_check(_screen.visible and _screen.title_label.text == _fight.victory_text, "처치 화면")
	await _frames(120)
	_check(_fight.state == BossFight.State.VICTORY, "처치 화면은 자동으로 안 넘어감")
	_fight.restart()
	await _frames(2)
	_check(not _boss.is_dead() and _boss.is_in_group(&"lockable") and _boss.get_state_name() == "IDLE", "재시작: 보스 부활·록온 가능")


func _test_hurt_hit_stop() -> void:
	await _restart_now()
	_player.data.hit_stop_on_hurt = _hurt_stop
	_player.hurtbox.receive_hit(5.0, _boss, 10.0)
	_check(HitStop.is_active() and Engine.time_scale < 0.1, "플레이어 피격 히트스톱 (%.2fs)" % _hurt_stop)
	var t0: int = Time.get_ticks_msec()
	while HitStop.is_active() and Time.get_ticks_msec() - t0 < 1000:
		await process_frame
	await process_frame
	_check(is_equal_approx(Engine.time_scale, 1.0), "히트스톱 후 정상 속도")


# --- 유틸 ----------------------------------------------------------------------------

func _check_reset(label: String) -> void:
	var spawn: Vector3 = (_main.get_node(^"Arena") as Arena).get_spawn_transform().origin
	_check(not _player.is_dead() and is_equal_approx(_player.health.current_health, _player.health.max_health),
		"%s: 플레이어 체력 가득" % label)
	_check(_player.global_position.distance_to(spawn) < 0.5, "%s: 아레나 입구" % label)
	_check(_player.heal.charges == 3 and is_equal_approx(_player.stamina.current, _player.stamina.max_stamina),
		"%s: 회복 3회·스태미나 리셋" % label)
	_check(is_equal_approx(_boss.health.current_health, _boss.max_health) and _boss.phase == 1 and _boss.stagger == 0.0,
		"%s: 보스 체력·페이즈·경직 리셋" % label)
	_check(is_zero_approx(_player.model.rotation.z), "%s: 사망 자세 복구" % label)
	_check(is_equal_approx(Engine.time_scale, 1.0), "%s: 시간 정상" % label)


func _restart_now() -> void:
	_fight.restart()
	await _frames(2)


func _frames(n: int) -> void:
	for i: int in n:
		await physics_frame


func _wait(cond: Callable, max_time: float = 3.0) -> void:
	var frames: int = 0
	while not cond.call() and frames < int(max_time / DT):
		await process_frame
		frames += 1
	if not cond.call():
		_check(false, "시간 초과 대기")


func _check(ok: bool, label: String) -> void:
	if ok:
		print("  ok   ", label)
	else:
		_fails += 1
		print("  FAIL ", label)
