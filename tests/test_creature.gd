extends SceneTree
## 헤드리스 검증: Creature 베이스의 데이터 적용·피해·사망 시그널.
## 실행: godot --headless --path . --script res://tests/test_creature.gd

const CREATURE_SCENE: PackedScene = preload("res://scenes/creatures/creature.tscn")
const SWORDFISH: CreatureData = preload("res://data/creatures/swordfish.tres")

var _fails: int = 0
var _log: Array[String] = []


func _initialize() -> void:
	var c: Creature = CREATURE_SCENE.instantiate() as Creature
	c.data = SWORDFISH
	c.damaged.connect(func(amount: float, _src: Node) -> void: _log.append("damaged %.0f" % amount))
	c.died.connect(func(_c: Creature) -> void: _log.append("died"))
	root.add_child(c)
	await process_frame  # _initialize 시점엔 root가 아직 트리 밖 → 한 프레임 뒤 _ready 완료

	_check(c.data.display_name == "황새치", "data 적용")
	_check(is_equal_approx(c.health.max_health, 100.0), "최대 체력 100")
	_check(c.get_collision_layer_value(3) and not c.get_collision_layer_value(2), "적 몸통 = boss 레이어 3")
	_check(c.hurtbox.get_collision_layer_value(6) and not c.hurtbox.get_collision_layer_value(5), "적 허트박스 = weakpoint 레이어 6")
	_check(c.hurtbox.get_creature() == c, "허트박스 → 주인 생물")

	c.hurtbox.receive_hit(30.0, null)
	_check(is_equal_approx(c.health.current_health, 70.0), "피격 후 체력 70")

	_check(is_equal_approx(c.model.scale.x, SWORDFISH.base_size), "모델 스케일 = base_size")
	_check(is_equal_approx(c.get_attack_power(), SWORDFISH.base_attack), "공격력 = base_attack")
	_check(not c.has_node("GrowthComponent"), "GrowthComponent 없음")

	c.hurtbox.receive_hit(9999.0, null)
	_check(c.is_dead(), "사망")
	c.hurtbox.receive_hit(10.0, null)  # 죽은 뒤 추가 피해는 무시

	var expected: Array[String] = ["damaged 30", "damaged 70", "died"]
	_check(_log == expected, "시그널 순서 %s" % [_log])

	print("[test_creature] %s (%d failed)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(_fails)


func _check(cond: bool, label: String) -> void:
	if cond:
		print("[test_creature] OK   ", label)
	else:
		_fails += 1
		push_error("[test_creature] FAIL " + label)
