class_name ResultScreen
extends CanvasLayer
## 보스전 결과 화면 (사망 / 처치). BossFight가 show_result()·hide_result()로 쓴다.
## 화면을 어둡게 덮고 큰 제목 + 안내문. 남은 자동 재시작 시간을 안내문에 표시.

@export var fade_time: float = 0.35

var _tween: Tween

@onready var dim: ColorRect = %Dim
@onready var title_label: Label = %Title
@onready var hint_label: Label = %Hint


func _ready() -> void:
	visible = false


func show_result(title: String, color: Color) -> void:
	title_label.text = title
	title_label.modulate = color
	hint_label.text = ""
	visible = true
	if _tween != null:
		_tween.kill()
	dim.modulate.a = 0.0
	title_label.scale = Vector2(1.15, 1.15)
	_tween = create_tween().set_parallel(true).set_ignore_time_scale(true)
	_tween.tween_property(dim, "modulate:a", 1.0, fade_time)
	_tween.tween_property(title_label, "scale", Vector2.ONE, fade_time).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func set_hint(text: String) -> void:
	hint_label.text = text


func hide_result() -> void:
	if _tween != null:
		_tween.kill()
	visible = false
