extends Node
## Dev-only autoload: lets Claude Code run the game and SEE the result.
##
## Usage (from the project root):
##   godot --path . -- --screenshot=screenshots/shot.png --frames=90
##   godot --path . res://scenes/some_test.tscn -- --screenshot=screenshots/test.png
##   godot --path . -- --screenshot=shot.png --frames=120 --hold=swim_forward,dash
##     (--hold: 지정한 Input Map 액션을 캡처까지 누른 상태로 유지 → 입력 경로 검증용)
##
## Everything after the bare `--` is a user arg (OS.get_cmdline_user_args()).
## Without --screenshot this node does nothing, so it is harmless in normal play.

var _shot_path: String = ""
var _frames: int = 60
var _count: int = 0


func _ready() -> void:
	# 일시정지 메뉴 등 트리가 멈춘 화면도 찍을 수 있게
	process_mode = Node.PROCESS_MODE_ALWAYS
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			_shot_path = arg.get_slice("=", 1)
		elif arg.begins_with("--frames="):
			_frames = maxi(1, int(arg.get_slice("=", 1)))
		elif arg.begins_with("--hold="):
			for action: String in arg.get_slice("=", 1).split(",", false):
				if InputMap.has_action(action):
					Input.action_press(action)
					print("[DebugCapture] holding action: ", action)
				else:
					push_warning("[DebugCapture] unknown action: " + action)
	if _shot_path.is_empty():
		set_process(false)
	else:
		print("[DebugCapture] will capture after %d frames -> %s" % [_frames, _shot_path])


func _process(_delta: float) -> void:
	_count += 1
	if _count < _frames:
		return
	set_process(false)
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var abs_path: String = _shot_path
	if not abs_path.is_absolute_path():
		abs_path = ProjectSettings.globalize_path("res://").path_join(_shot_path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var err: Error = img.save_png(abs_path)
	print("[DebugCapture] saved %s (err=%d)" % [abs_path, err])
	get_tree().quit()
