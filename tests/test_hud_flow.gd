extends SceneTree
## 헤드리스 검증: P9 HUD + 보스전 흐름 (main.tscn).
##   보스 등장 이름 2초 · 플레이어 체력(잔상)·스태미나·회복 칸 · 보스 체력바 노란 잔상 · 경직 게이지
##   조준점 · Esc 일시정지(멈춤·계속·다시 시작) · 승리 화면(보스 이름·클리어 시간)
## 실행: godot --headless --fixed-fps 60 --path . --script res://tests/test_hud_flow.gd

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const DT: float = 1.0 / 60.0

var _fails: int = 0
var _main: Node
var _player: Creature
var _boss: Boss
var _fight: BossFight
var _hud: HUD
var _pause: PauseMenu


func _initialize() -> void:
	_main = MAIN_SCENE.instantiate()
	root.add_child(_main)
	current_scene = _main
	await process_frame
	await _frames(2)
	_player = _main.get_node(^"Player") as Creature
	_boss = _main.get_node(^"HarpoonDiver") as Boss
	_fight = _main.get_node(^"BossFight") as BossFight
	_hud = _main.get_node(^"HUD") as HUD
	_pause = _main.get_node(^"PauseMenu") as PauseMenu
	_player.data.hit_stop_on_hurt = 0.0
	_boss.set_physics_process(false)

	await _test_intro()
	await _test_player_gauges()
	await _test_boss_bar()
	await _test_crosshair()
	await _test_pause()
	await _test_victory()

	HitStop.reset()
	paused = false
	print("[test_hud_flow] %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(_fails)


func _test_intro() -> void:
	_check(_hud.boss_panel.visible and _hud.boss_name.text == "작살 어부", "하단 보스 이름 + 체력바")
	_check(_hud.is_intro_showing() and _hud.intro_title.text == "작살 어부", "등장: 보스 이름 크게")
	await _frames(int(2.2 / DT))
	_check(not _hud.is_intro_showing(), "2초 뒤 이름 사라짐")


func _test_player_gauges() -> void:
	_check(_hud.heal_pips.get_child_count() == 3, "회복 칸 3개")
	_player.hurtbox.receive_hit(30.0, _boss, 0.0)
	await _frames(2)
	_check(is_equal_approx(_hud.health_bar.ratio, 0.7) and _hud.health_bar.ghost_ratio > 0.99, "체력 70% + 잔상 남음")
	await _frames(int(1.5 / DT))
	_check(is_equal_approx(_hud.health_bar.ghost_ratio, 0.7), "잔상이 따라 줄어듦")
	_player.stamina.try_consume(40.0)
	await _frames(1)
	_check(absf(_hud.stamina_bar.ratio - 0.6) < 0.02, "스태미나 60%% (%.2f)" % _hud.stamina_bar.ratio)
	_player.heal.try_start()
	await _frames(2)
	var full: int = 0
	for pip: Node in _hud.heal_pips.get_children():
		if (pip as ColorRect).color == HUD.PIP_FULL:
			full += 1
	_check(full == 2, "회복 쓰면 칸 줄어듦 (%d)" % full)
	await _frames(70)


func _test_boss_bar() -> void:
	_boss.health.take_damage(100.0)
	await _frames(2)
	_check(is_equal_approx(_hud.boss_bar.ratio, 0.8) and _hud.boss_bar.ghost_ratio > 0.99, "보스 80% + 노란 잔상")
	await _frames(int(0.4 / DT))
	_check(_hud.boss_bar.ghost_ratio > 0.99, "잔상은 잠깐 머묾")
	await _frames(int(1.2 / DT))
	_check(is_equal_approx(_hud.boss_bar.ghost_ratio, 0.8), "잔상이 천천히 따라옴")
	_boss.add_stagger(40.0)
	await _frames(1)
	_check(is_equal_approx(_hud.stagger_bar.ratio, 0.4), "경직 게이지 40%")


func _test_crosshair() -> void:
	_check(not _hud.crosshair.visible, "평소 조준점 없음")
	Input.action_press(&"aim")
	await _frames(20)
	_check(_hud.crosshair.visible, "aim → 조준점")
	Input.action_release(&"aim")
	await _frames(20)
	_check(not _hud.crosshair.visible, "aim 뗌 → 조준점 숨김")


func _test_pause() -> void:
	_boss.set_physics_process(true)
	await _frames(5)
	await _press_pause()
	_check(_pause.is_open() and paused, "Esc → 일시정지 (트리 멈춤)")
	var t0: float = _boss.get_state_time()
	var ft: float = _fight.fight_time
	await _frames(30)
	_check(is_equal_approx(_boss.get_state_time(), t0) and is_equal_approx(_fight.fight_time, ft), "멈춘 동안 보스·시간 정지")
	await _press_pause()
	_check(not _pause.is_open() and not paused, "Esc 다시 → 계속")
	_boss.health.take_damage(50.0)
	_pause.open()
	_pause.restart_button.pressed.emit()
	await _frames(2)
	_check(not paused and is_equal_approx(_boss.health.current_health, _boss.max_health), "메뉴 '다시 시작' → 보스 체력 리셋")
	_check(_hud.is_intro_showing(), "재시작 → 등장 이름 다시")
	_check(is_equal_approx(_hud.boss_bar.ghost_ratio, 1.0) and is_equal_approx(_hud.health_bar.ratio, 1.0), "재시작 → 바 즉시 가득")


func _test_victory() -> void:
	_boss.set_physics_process(false)
	await _frames(int(2.0 / DT))
	_boss.health.take_damage(99999.0)
	while _fight.state != BossFight.State.VICTORY:
		await process_frame
	var hint: String = _fight.result_screen.hint_label.text
	_check(_fight.result_screen.visible and hint.contains("작살 어부 처치") and hint.contains("0:0"),
		"승리 화면: 보스 이름 + 클리어 시간 (%s)" % hint.replace("\n", " / "))


func _press_pause() -> void:
	var ev: InputEventAction = InputEventAction.new()
	ev.action = &"pause"
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	var up: InputEventAction = InputEventAction.new()
	up.action = &"pause"
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _check(ok: bool, label: String) -> void:
	if ok:
		print("  ok   ", label)
	else:
		_fails += 1
		print("  FAIL ", label)
