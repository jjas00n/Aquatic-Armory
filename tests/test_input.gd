extends SceneTree
## 헤드리스 검증: 필수 Input Map 액션이 전부 등록됐는지 확인.
## 실행: godot --headless --path . --script res://tests/test_input.gd

const REQUIRED: Array[StringName] = [
	&"swim_forward", &"swim_back", &"turn_left", &"turn_right",
	&"dash", &"dodge", &"attack", &"aim", &"special", &"guard",
	&"heal", &"lock_on", &"pause",
	&"ascend", &"descend",  # 임시: P2-fix에서 제거
]
## 컨셉 전환으로 없어진 액션 — 남아 있으면 실패
const REMOVED: Array[StringName] = [&"eat", &"toggle_view", &"strafe_left", &"strafe_right"]


func _initialize() -> void:
	var missing: int = 0
	for action: StringName in REQUIRED:
		if not InputMap.has_action(action) or InputMap.action_get_events(action).is_empty():
			push_error("[test_input] missing action: %s" % action)
			missing += 1
		else:
			print("[test_input] OK %s -> %s" % [action, InputMap.action_get_events(action)[0].as_text()])
	for action: StringName in REMOVED:
		if InputMap.has_action(action):
			push_error("[test_input] removed action still exists: %s" % action)
			missing += 1
	print("[test_input] %s (%d missing)" % ["PASS" if missing == 0 else "FAIL", missing])
	quit(missing)
