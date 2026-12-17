extends Node3D
## test_boss_dummy.tscn: 아레나 + 플레이어 + 샌드백 보스.
## 플레이어 무기는 P6 전이라 임시 "찌르기": 좌클릭 → 8m 안 정면(또는 록온)이면 피해 12 / 경직 20.
##   록온 부위가 Back(노란 약점)이면 약점 허트박스를 찌름 (×2).
## 실행 인자 `-- --auto-poke`: 0.5초마다 자동으로 보스를 찌름 (스크린샷 검증용).

@export var poke_damage: float = 12.0
@export var poke_stagger: float = 20.0
@export var poke_range: float = 8.0

var _auto_poke: bool = false
var _auto_timer: float = 0.0
var _end_timer: float = -1.0

@onready var arena: Arena = $Arena
@onready var player: Creature = $Player
@onready var boss: Boss = $SandbagBoss
@onready var boss_label: Label = %BossLabel
@onready var player_label: Label = %PlayerLabel
@onready var banner: Label = %Banner


func _ready() -> void:
	_auto_poke = OS.get_cmdline_user_args().has("--auto-poke")
	if not player.is_node_ready():
		await player.ready
	player.teleport(arena.get_spawn_transform())
	boss.died.connect(func() -> void: _finish("처치!"))
	player.died.connect(func(_c: Creature) -> void: _finish("먹혔다..."))


func _physics_process(delta: float) -> void:
	if Input.is_action_just_pressed(&"attack"):
		_poke(false)
	if _auto_poke:
		_auto_timer += delta
		if _auto_timer >= 0.5:
			_auto_timer = 0.0
			_poke(true)
	if _end_timer >= 0.0:
		_end_timer -= delta
		if _end_timer < 0.0:
			get_tree().reload_current_scene()


func _process(_delta: float) -> void:
	boss_label.text = "%s   HP %.0f / %.0f   경직 %.0f / %.0f   [%s]   페이즈 %d%s" % [
		boss.display_name, boss.health.current_health, boss.health.max_health,
		boss.stagger, boss.stagger_max, boss.get_state_name(), boss.phase,
		("   — " + boss.current_attack.display_name) if boss.current_attack != null else ""]
	player_label.text = "HP %.0f   스태미나 %.0f%s" % [player.health.current_health, player.stamina.current,
		"   무적" if player.health.invincible else ""]


func _poke(force: bool) -> void:
	if boss.is_dead() or player.is_dead():
		return
	var to_boss: Vector3 = boss.global_position - player.global_position
	var lock_on: LockOn = player.get_node("LockOn") as LockOn
	var locked_on_boss: bool = lock_on.is_locked() and lock_on.target == boss
	if not force:
		if to_boss.length() > poke_range:
			return
		if not locked_on_boss and player.get_forward().dot(to_boss.normalized()) < 0.3:
			return
	var hurtboxes: Array[Hurtbox] = boss.get_hurtboxes()
	var target_hb: Hurtbox = hurtboxes[0]
	if locked_on_boss and lock_on.point != null and lock_on.point.name == &"Back":
		for hb: Hurtbox in hurtboxes:
			if hb.is_weakpoint:
				target_hb = hb
	target_hb.receive_hit(poke_damage, player, poke_stagger)


func _finish(text: String) -> void:
	banner.text = text
	banner.visible = true
	_end_timer = 3.0
