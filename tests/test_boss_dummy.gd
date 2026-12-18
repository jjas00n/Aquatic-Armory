extends Node3D
## test_boss_dummy.tscn: 아레나 + 플레이어(황새치) + 샌드백 보스.
## 좌클릭 베기 3연타 · Q 돌진 베기 · 베기 직후 S = 회전 후퇴 → 바로 좌클릭 = 역류 찌르기.
## 실행 인자 `-- --auto-combo`: 보스 앞에서 자동으로 베기 → 후퇴 → 찌르기 반복 (스크린샷 검증용).

## 자동 모드: 보스와의 거리 (m)
@export var auto_distance: float = 3.6

var _auto_combo: bool = false
var _auto_step: int = 0
var _end_timer: float = -1.0

@onready var arena: Arena = $Arena
@onready var player: Creature = $Player
@onready var boss: Boss = $SandbagBoss
@onready var boss_label: Label = %BossLabel
@onready var player_label: Label = %PlayerLabel
@onready var banner: Label = %Banner


func _ready() -> void:
	_auto_combo = OS.get_cmdline_user_args().has("--auto-combo")
	if not player.is_node_ready():
		await player.ready
	if _auto_combo:
		# 보스 정면 가까이, 보스를 바라보게 (보스 AI는 멈춤)
		boss.set_physics_process(false)
		var pos: Vector3 = boss.global_position + boss.get_forward() * auto_distance
		player.teleport(Transform3D(Basis.looking_at(boss.global_position - pos, Vector3.UP), pos))
	else:
		player.teleport(arena.get_spawn_transform())
	boss.died.connect(func() -> void: _finish("처치!"))
	player.died.connect(func(_c: Creature) -> void: _finish("먹혔다..."))


func _physics_process(_delta: float) -> void:
	if _auto_combo:
		_drive_auto_combo()
	if _end_timer >= 0.0:
		_end_timer -= _delta
		if _end_timer < 0.0:
			get_tree().reload_current_scene()


## 베기 1 → 베기 2 → (후퇴 창) S → (찌르기 창) 공격 → 처음부터
func _drive_auto_combo() -> void:
	var w: WeaponBase = player.weapon
	if w == null or boss.is_dead():
		return
	match _auto_step:
		0, 1:
			if w.try_attack():
				_auto_step += 1
		2:
			if w.try_back():
				_auto_step = 3
			elif not w.is_busy() and not w.try_back():
				_auto_step = 4  # 창을 놓침 → 처음부터
		3:
			if w.try_attack():
				_auto_step = 4
		4:
			if not w.is_busy():
				var pos: Vector3 = boss.global_position + boss.get_forward() * auto_distance
				player.teleport(Transform3D(Basis.looking_at(boss.global_position - pos, Vector3.UP), pos))
				player.stamina.set_current(player.stamina.max_stamina)
				_auto_step = 0


func _process(_delta: float) -> void:
	boss_label.text = "%s   HP %.0f / %.0f   경직 %.0f / %.0f   [%s]   페이즈 %d%s" % [
		boss.display_name, boss.health.current_health, boss.health.max_health,
		boss.stagger, boss.stagger_max, boss.get_state_name(), boss.phase,
		("   — " + boss.current_attack.display_name) if boss.current_attack != null else ""]
	var w: WeaponBase = player.weapon
	player_label.text = "HP %.0f   스태미나 %.0f%s%s" % [player.health.current_health, player.stamina.current,
		"   무적" if player.health.invincible else "",
		("   [%s]" % w.current_move.display_name) if w != null and w.current_move != null else ""]


func _finish(text: String) -> void:
	banner.text = text
	banner.visible = true
	_end_timer = 3.0
