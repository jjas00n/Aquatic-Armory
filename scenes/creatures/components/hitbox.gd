class_name Hitbox
extends Area3D
## 공격 판정 영역 (보스 공격: 레이어 7 → 마스크 5 / 플레이어 무기: 레이어 4 → 마스크 6).
## active를 켜는 동안 닿은 Hurtbox에 receive_hit(). 한 번 켜질 때마다 같은 대상은 1회만 맞힌다.
## "같은 대상" = 같은 HealthComponent (보스 몸통 + 약점처럼 허트박스가 여럿이어도 1회).
## 같은 프레임에 여러 부위가 겹치면 damage_multiplier가 가장 큰 부위(약점)를 맞힌다.
## active는 AnimationPlayer 트랙으로 켜고 끈다 (CLAUDE.md: 히트박스 on/off는 애니메이션으로).

signal hit(hurtbox: Hurtbox, damage_dealt: float)

@export var damage: float = 10.0
@export var stagger: float = 0.0
@export_range(1, 32) var layer: int = 7
@export_range(1, 32) var target_layer: int = 5
## 켜져 있을 때 디버그용으로 보일 노드 (선택)
@export var debug_visual: Node3D

## 이 히트박스의 주인 (피해 출처로 전달)
var source: Node
## true면 active여도 판정 안 함 (멈춘 투사체 등 — 코드가 상황에 따라 끔)
var suppressed: bool = false

@export var active: bool = false:
	set(value):
		if value == active:
			return
		active = value
		if is_node_ready():
			_apply_active()

var _already_hit: Dictionary[Object, bool] = {}


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	set_collision_layer_value(layer, true)
	set_collision_mask_value(target_layer, true)
	monitorable = false
	if source == null:
		source = owner
	area_entered.connect(_on_area_entered)
	_apply_active()


func _apply_active() -> void:
	monitoring = active
	if debug_visual != null:
		debug_visual.visible = active
	if active:
		_already_hit.clear()
		# 켜진 순간 이미 겹쳐 있는 대상도 맞힘 (다음 물리 프레임에 판정)
		_check_overlaps.call_deferred()


func _physics_process(_delta: float) -> void:
	if active:
		_check_overlaps()


func _check_overlaps() -> void:
	if not active or not monitoring or suppressed:
		return
	# 대상(체력)별로 배율이 가장 큰 부위 하나만
	var best: Dictionary[Object, Hurtbox] = {}
	for area: Area3D in get_overlapping_areas():
		var hurtbox: Hurtbox = area as Hurtbox
		if hurtbox == null:
			continue
		var key: Object = _target_key(hurtbox)
		if _already_hit.has(key):
			continue
		var prev: Hurtbox = best.get(key) as Hurtbox
		if prev == null or hurtbox.damage_multiplier > prev.damage_multiplier:
			best[key] = hurtbox
	for key: Object in best.keys():
		_hit(key, best[key])


func _on_area_entered(_area: Area3D) -> void:
	# 같은 물리 스텝에 여러 부위가 들어오면 시그널이 하나씩 오므로, 다 들어온 뒤 한 번에 판정
	if active:
		_check_overlaps.call_deferred()


func _hit(key: Object, hurtbox: Hurtbox) -> void:
	_already_hit[key] = true
	if hurtbox.is_invincible():
		# 회피 무적: 이번 활성 구간 동안 다시 맞히지 않음 (흘려낸 공격)
		hurtbox.receive_hit(damage, source, stagger)
		return
	var dealt: float = hurtbox.receive_hit(damage, source, stagger)
	hit.emit(hurtbox, dealt)


static func _target_key(hurtbox: Hurtbox) -> Object:
	return hurtbox.health if hurtbox.health != null else hurtbox
