class_name PauseMenu
extends CanvasLayer
## 일시정지 메뉴 (Esc). 트리를 멈추고 마우스를 풀어 준다. 이 노드는 멈춘 동안에도 동작 (PROCESS_MODE_ALWAYS).
##   계속 / 다시 시작 (restart_requested → BossFight) / 종료

signal resumed
signal restart_requested
signal quit_requested

@onready var resume_button: Button = %ResumeButton
@onready var restart_button: Button = %RestartButton
@onready var quit_button: Button = %QuitButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	resume_button.pressed.connect(close)
	restart_button.pressed.connect(func() -> void:
		close()
		restart_requested.emit())
	quit_button.pressed.connect(func() -> void: quit_requested.emit())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"pause"):
		if visible:
			close()
		else:
			open()
		get_viewport().set_input_as_handled()


func is_open() -> bool:
	return visible


func open() -> void:
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	resume_button.grab_focus()


func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	resumed.emit()
