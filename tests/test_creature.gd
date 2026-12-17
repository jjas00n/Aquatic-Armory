extends SceneTree
## 헤드리스 검증: Creature 베이스의 데이터 적용·피해·성장·사망 시그널.
## 실행: godot --headless --path . --script res://tests/test_creature.gd

const CREATURE_SCENE: PackedScene = preload("res://scenes/creatures/creature.tscn")
const SWORDFISH: CreatureData = preload("res://data/creatures/swordfish.tres")

var _fails: int = 0
var _log: Array[String] = []


func _initialize() -> void:
	var c: Creature = CREATURE_SCENE.instantiate() as Creature
	c.data = SWORDFISH
	c.damaged.connect(func(amount: float, _src: Node) -> void: _log.append("damaged %.0f" % amount))
	c.leveled_up.connect(func(lv: int) -> void: _log.append("leveled_up %d" % lv))
	c.died.connect(func(_c: Creature) -> void: _log.append("died"))
	root.add_child(c)
	await process_frame  # _initialize 시점엔 root가 아직 트리 밖 → 한 프레임 뒤 _ready 완료

	_check(c.data.display_name == "황새치", "data 적용")
	_check(is_equal_approx(c.health.max_health, 100.0), "최대 체력 100")
	_check(c.get_collision_layer_value(3) and not c.get_collision_layer_value(2), "NPC 레이어 3")
	_check(c.hurtbox.get_collision_layer_value(5), "허트박스 레이어 5")
	_check(c.hurtbox.get_creature() == c, "허트박스 → 주인 생물")

	c.hurtbox.receive_hit(30.0, null)
	_check(is_equal_approx(c.health.current_health, 70.0), "피격 후 체력 70")

	c.growth.add_xp(100.0)  # 100 → 레벨 2
	_check(c.get_level() == 2, "레벨 2")
	_check(is_equal_approx(c.get_size(), 1.25), "레벨 2 크기 1.25")
	_check(is_equal_approx(c.model.scale.x, 1.25), "모델 스케일 반영")
	_check(is_equal_approx(c.health.max_health, 125.0), "레벨 2 최대 체력 125")
	_check(is_equal_approx(c.get_attack_power(), 20.0), "레벨 2 공격력 20")

	c.growth.add_xp(100000.0)
	_check(c.get_level() == 5 and c.growth.is_max_level(), "최대 레벨 5에서 멈춤")

	c.hurtbox.receive_hit(9999.0, null)
	_check(c.is_dead(), "사망")
	c.hurtbox.receive_hit(10.0, null)  # 죽은 뒤 추가 피해는 무시

	var expected: Array[String] = ["damaged 30", "leveled_up 2", "leveled_up 3", "leveled_up 4", "leveled_up 5", "damaged 140", "died"]
	_check(_log == expected, "시그널 순서 %s" % [_log])

	print("[test_creature] %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(_fails)


func _check(cond: bool, label: String) -> void:
	if cond:
		print("[test_creature] OK   ", label)
	else:
		_fails += 1
		push_error("[test_creature] FAIL " + label)
