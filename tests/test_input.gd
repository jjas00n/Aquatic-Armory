extends SceneTree
## 헤드리스 검증: 필수 Input Map 액션이 전부 등록됐는지 확인.
## 실행: godot --headless --path . --script res://tests/test_input.gd

const REQUIRED: Array[StringName] = [
	&"swim_forward", &"swim_back", &"strafe_left", &"strafe_right",
	&"ascend", &"descend", &"dash", &"attack", &"special", &"eat",
	&"toggle_view", &"pause",
]


func _initialize() -> void:
	var missing: int = 0
	for action: StringName in REQUIRED:
		if not InputMap.has_action(action) or InputMap.action_get_events(action).is_empty():
			push_error("[test_input] missing action: %s" % action)
			missing += 1
		else:
			print("[test_input] OK %s -> %s" % [action, InputMap.action_get_events(action)[0].as_text()])
	print("[test_input] %s (%d missing)" % ["PASS" if missing == 0 else "FAIL", missing])
	quit(missing)
