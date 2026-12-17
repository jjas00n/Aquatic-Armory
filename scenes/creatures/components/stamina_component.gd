class_name StaminaComponent
extends Node
## 공용 스태미나 게이지. 대시·회피·공격·특수·가드가 모두 여기서 소모한다.
## 소모한 뒤 regen_delay초 동안은 회복하지 않는다 (소울라이크: 행동 후 잠깐 쉬어야 회복).

signal changed(current: float, maximum: float)
signal depleted

var max_stamina: float = 100.0
var current: float = 100.0
var regen_rate: float = 40.0
var regen_delay: float = 0.6

var _delay_timer: float = 0.0


func setup(maximum: float, rate: float, delay: float) -> void:
	max_stamina = maxf(1.0, maximum)
	regen_rate = rate
	regen_delay = delay
	current = max_stamina
	_delay_timer = 0.0
	changed.emit(current, max_stamina)


func has(amount: float) -> bool:
	return current >= amount


## 한 번에 amount 소모. 부족하면 소모하지 않고 false.
func try_consume(amount: float) -> bool:
	if current < amount:
		return false
	_spend(amount)
	return true


## 지속 소모 (대시 유지 등). 부족해도 0까지 깎는다. 0이 되면 depleted.
func drain(amount: float) -> void:
	_spend(minf(amount, current))


## 직접 값 지정 (테스트·디버그용).
func set_current(value: float) -> void:
	current = clampf(value, 0.0, max_stamina)
	changed.emit(current, max_stamina)


func get_ratio() -> float:
	return current / max_stamina


func is_regen_delayed() -> bool:
	return _delay_timer > 0.0


func _spend(amount: float) -> void:
	current = maxf(0.0, current - amount)
	_delay_timer = regen_delay
	changed.emit(current, max_stamina)
	if current <= 0.0:
		depleted.emit()


func _physics_process(delta: float) -> void:
	if _delay_timer > 0.0:
		_delay_timer = maxf(0.0, _delay_timer - delta)
		return
	if current >= max_stamina:
		return
	current = minf(max_stamina, current + regen_rate * delta)
	changed.emit(current, max_stamina)
