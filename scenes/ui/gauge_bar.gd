class_name GaugeBar
extends Control
## 가로 게이지 (체력·스태미나·보스 체력·경직). set_ratio(0~1).
## 줄어들면 잔상(ghost)이 ghost_delay 뒤 ghost_speed로 천천히 따라 줄어든다 (받은 피해가 보임).
## 늘어나면 잔상 없이 바로. 그리기는 _draw (노드 하나).

@export var fill_color: Color = Color(0.85, 0.15, 0.15)
@export var ghost_color: Color = Color(1.0, 0.85, 0.3)
@export var back_color: Color = Color(0.0, 0.0, 0.0, 0.55)
@export var border_color: Color = Color(1.0, 1.0, 1.0, 0.35)
## 잔상 사용 (false면 바로 줄어듦 — 스태미나 등)
@export var use_ghost: bool = true
## 잔상이 줄어들기 시작할 때까지 (초)
@export var ghost_delay: float = 0.5
## 잔상이 줄어드는 속도 (비율/초)
@export var ghost_speed: float = 0.5
## 바를 깜빡이게 (페이즈 무적 등)
@export var blink: bool = false

var ratio: float = 1.0
var ghost_ratio: float = 1.0

var _ghost_wait: float = 0.0
var _blink_t: float = 0.0


func set_ratio(value: float, instant: bool = false) -> void:
	value = clampf(value, 0.0, 1.0)
	if instant or not use_ghost:
		ghost_ratio = value
	elif value < ratio:
		_ghost_wait = ghost_delay
		ghost_ratio = maxf(ghost_ratio, ratio)
	elif value > ghost_ratio:
		ghost_ratio = value
	ratio = value
	queue_redraw()


func _process(delta: float) -> void:
	if blink:
		_blink_t += delta
		queue_redraw()
	if ghost_ratio <= ratio:
		return
	if _ghost_wait > 0.0:
		_ghost_wait -= delta
		return
	ghost_ratio = maxf(ratio, ghost_ratio - ghost_speed * delta)
	queue_redraw()


func _draw() -> void:
	var r: Rect2 = Rect2(Vector2.ZERO, size)
	draw_rect(r, back_color)
	if ghost_ratio > ratio:
		draw_rect(Rect2(0, 0, size.x * ghost_ratio, size.y), ghost_color)
	var fill: Color = fill_color
	if blink:
		fill = fill.lerp(Color.WHITE, 0.5 + 0.5 * sin(_blink_t * 12.0))
	draw_rect(Rect2(0, 0, size.x * ratio, size.y), fill)
	draw_rect(r, border_color, false, 1.0)
