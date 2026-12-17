extends Node3D
## test_dodge.tscn: 0.5초마다 플레이어 쪽으로 테스트 탄 발사 + 무적·스태미나 상태 표시.
## 실행 인자 `-- --auto-dodge`: 탄이 가까우면 자동으로 Space(회피) → 스크린샷 검증용.

const PROJECTILE: GDScript = preload("res://tests/test_projectile.gd")
const GROUP: StringName = &"test_projectile"

@export var fire_interval: float = 0.5
@export var spawn_distance: float = 14.0
## 자동 회피: 탄이 이 거리 안으로 들어오면 회피
@export var auto_dodge_range: float = 3.5

var _timer: float = 0.0
var _hits: int = 0
var _evades: int = 0
var _auto_dodge: bool = false
var _release_dodge_in: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

@onready var player: Creature = $Player
@onready var status_label: Label = %StatusLabel
@onready var iframe_label: Label = %IframeLabel


func _ready() -> void:
	_auto_dodge = OS.get_cmdline_user_args().has("--auto-dodge")
	_rng.seed = 7
	if not player.is_node_ready():
		await player.ready
	player.hurtbox.hit_received.connect(func(_d: float, _s: Node, _st: float) -> void: _hits += 1)
	player.hurtbox.hit_evaded.connect(func(_d: float, _s: Node) -> void: _evades += 1)
	player.died.connect(func(_c: Creature) -> void: player.health.setup.call_deferred(player.data.max_health))


func _physics_process(delta: float) -> void:
	_timer += delta
	if _timer >= fire_interval:
		_timer -= fire_interval
		_fire()
	if _auto_dodge:
		_update_auto_dodge()


func _process(_delta: float) -> void:
	status_label.text = "HP %.0f / %.0f    스태미나 %.0f    회피 성공 %d    피격 %d%s" % [
		player.health.current_health, player.health.max_health, player.stamina.current,
		_evades, _hits, "    [자동 회피]" if _auto_dodge else ""]
	iframe_label.visible = player.health.invincible


func _fire() -> void:
	var dir: Vector3 = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.3, 0.6), _rng.randf_range(-1, 1))
	if dir.length_squared() < 0.01:
		dir = Vector3.FORWARD
	dir = dir.normalized()
	var p: Area3D = PROJECTILE.new()
	p.add_to_group(GROUP)
	# 트리에 넣기 전에 위치 지정 (원점=플레이어 위치에서 한 프레임 겹치는 것 방지). 이 노드는 원점에 있음.
	p.position = player.global_position + dir * spawn_distance
	p.set(&"direction", -dir)
	add_child(p)


func _update_auto_dodge() -> void:
	if _release_dodge_in > 0:
		_release_dodge_in -= 1
		if _release_dodge_in == 0:
			Input.action_release(&"dodge")
		return
	for node: Node in get_tree().get_nodes_in_group(GROUP):
		var p: Area3D = node as Area3D
		var to_player: Vector3 = player.global_position - p.global_position
		var incoming: bool = (p.get(&"direction") as Vector3).dot(to_player) > 0.0
		if incoming and to_player.length() < auto_dodge_range and player.motor.can_dodge():
			Input.action_press(&"dodge")
			_release_dodge_in = 2
			return
