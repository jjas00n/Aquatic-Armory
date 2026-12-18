class_name HitStop
extends RefCounted
## 히트스톱: 잠깐 게임 시간을 거의 멈춘다 (Engine.time_scale). 겹치면 가장 늦게 끝나는 쪽 기준.
## 사용: HitStop.apply(get_tree(), 0.06)
## 슬로모 등 "평소 시간 배율"은 set_base_scale()로 — 히트스톱이 끝나면 그 값으로 돌아간다.

## 멈춤 동안의 time_scale (0이면 물리 틱이 완전히 멈춰서 아주 작은 값)
const FROZEN_SCALE: float = 0.03

static var _end_msec: int = 0
static var _generation: int = 0
## 히트스톱이 아닐 때의 time_scale (사망 슬로모 등)
static var base_scale: float = 1.0


static func set_base_scale(value: float) -> void:
	base_scale = value
	if not is_active():
		Engine.time_scale = value


## 모든 시간 효과 해제 (재시작)
static func reset() -> void:
	_generation += 1
	_end_msec = 0
	base_scale = 1.0
	Engine.time_scale = 1.0


static func apply(tree: SceneTree, duration: float) -> void:
	if tree == null or duration <= 0.0:
		return
	_end_msec = maxi(_end_msec, Time.get_ticks_msec() + int(duration * 1000.0))
	_generation += 1
	var my_gen: int = _generation
	Engine.time_scale = minf(FROZEN_SCALE, base_scale)
	# 실제 시간(ms)으로 기다림 — 타이머 delta는 time_scale·프레임 상한에 영향받을 수 있어서 직접 잰다
	while Time.get_ticks_msec() < _end_msec:
		await tree.process_frame
		if my_gen != _generation:
			return  # 더 나중에 건 히트스톱(또는 reset)이 복구를 맡음
	Engine.time_scale = base_scale


static func is_active() -> bool:
	return Time.get_ticks_msec() < _end_msec
