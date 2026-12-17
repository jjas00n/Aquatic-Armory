class_name InputBuffer
extends RefCounted
## 입력 버퍼: 지금 실행할 수 없는 입력(회피 중 누른 다음 회피 등)을 window초 동안 기억한다.
## 사용: 눌린 순간 push() → 매 물리 프레임 tick() → 실행 가능해지면 consume().

var window: float = 0.15

var _pending: Dictionary[StringName, float] = {}


func _init(window_seconds: float = 0.15) -> void:
	window = window_seconds


func push(action: StringName) -> void:
	_pending[action] = window


func has(action: StringName) -> bool:
	return _pending.has(action)


## 있으면 꺼내고 true.
func consume(action: StringName) -> bool:
	return _pending.erase(action)


func clear(action: StringName) -> void:
	_pending.erase(action)


func tick(delta: float) -> void:
	for action: StringName in _pending.keys():
		_pending[action] -= delta
		if _pending[action] <= 0.0:
			_pending.erase(action)
