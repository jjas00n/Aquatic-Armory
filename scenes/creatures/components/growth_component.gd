class_name GrowthComponent
extends Node
## XP와 레벨 관리. 수치는 CreatureData에서 읽는다.

signal xp_changed(xp: float, xp_to_next: float)
signal leveled_up(new_level: int)

var level: int = 1
var xp: float = 0.0

var _data: CreatureData


func setup(data: CreatureData) -> void:
	_data = data
	level = 1
	xp = 0.0
	xp_changed.emit(xp, get_xp_to_next())


## 다음 레벨까지 필요한 XP. 최대 레벨이면 0.
func get_xp_to_next() -> float:
	if _data == null or is_max_level():
		return 0.0
	return _data.xp_to_level_2 * pow(_data.xp_growth, level - 1)


func is_max_level() -> bool:
	return _data != null and level >= _data.max_level


func add_xp(amount: float) -> void:
	if _data == null or amount <= 0.0 or is_max_level():
		return
	xp += amount
	while not is_max_level() and xp >= get_xp_to_next():
		xp -= get_xp_to_next()
		level += 1
		leveled_up.emit(level)
	if is_max_level():
		xp = 0.0
	xp_changed.emit(xp, get_xp_to_next())
