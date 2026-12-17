extends Node3D
## test_creature.tscn 전용: 오른쪽 생물을 최대 레벨로 키워서 크기 비교.

@onready var big: Creature = $Big


func _ready() -> void:
	big.growth.add_xp(100000.0)
	print("[test_creature_view] big level=%d size=%.2f" % [big.get_level(), big.get_size()])
