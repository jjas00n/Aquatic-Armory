class_name BossFight
extends Node
## 보스전 흐름 (아레나 + 플레이어 + 보스를 묶음). 씬 리로드 없이 즉시 재시작한다.
##   시작: 플레이어를 아레나 입구(PlayerSpawn)로.
##   플레이어 사망: 슬로모(death_slowmo_time, 실제 시간) → 결과 화면 → R 또는 auto_restart_time 뒤 재시작
##   보스 처치:     슬로모 → "처치!" 화면 → R로 다시 싸우기 (승리 연출·보상은 P9 / 3단계)
##   재시작: 보스 reset_fight() (체력·페이즈 리셋), 플레이어 revive() (체력·스태미나·회복 횟수 리셋)
## 대기 시간은 실제 시간 기준 (슬로모·히트스톱 영향 없음).

signal restarted
signal player_defeated
signal boss_defeated

enum State { FIGHTING, ENDING, DEFEAT, VICTORY }

@export var arena: Arena
@export var player: Creature
## 비워도 됨 (보스 없는 연습 아레나)
@export var boss: Boss
@export var result_screen: ResultScreen

@export_group("Timing (실제 초)")
@export var death_slowmo_scale: float = 0.25
@export var death_slowmo_time: float = 1.0
## 사망 화면이 뜬 뒤 자동 재시작까지 (0 이하 = R만)
@export var auto_restart_time: float = 2.0
@export var victory_slowmo_time: float = 0.8

@export_group("Text")
@export var defeat_text: String = "먹혔다..."
@export var defeat_color: Color = Color(0.9, 0.25, 0.2)
@export var victory_text: String = "처치!"
@export var victory_color: Color = Color(1.0, 0.85, 0.3)

var state: State = State.FIGHTING

var _timer: float = 0.0
var _victory: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if player == null or arena == null:
		push_error("[BossFight] arena·player를 지정해야 함")
		return
	if not player.is_node_ready():
		await player.ready
	player.teleport(arena.get_spawn_transform())
	player.died.connect(_on_player_died)
	if boss != null:
		boss.died.connect(_on_boss_died)


func _process(delta: float) -> void:
	# _process delta는 time_scale이 곱해져 있음 → 실제 시간으로 환산
	var real: float = delta / maxf(Engine.time_scale, 0.0001)
	match state:
		State.ENDING:
			_timer -= real
			if _timer <= 0.0:
				_show_result()
		State.DEFEAT:
			if auto_restart_time > 0.0:
				_timer -= real
				if result_screen != null:
					result_screen.set_hint("R: 바로 재도전   (%d초 후 자동)" % ceili(maxf(0.0, _timer)))
				if _timer <= 0.0:
					restart()
					return
			if Input.is_action_just_pressed(&"heal"):
				restart()
		State.VICTORY:
			if Input.is_action_just_pressed(&"heal"):
				restart()


## 아레나 입구에서 즉시 재시작 (보스 체력 리셋)
func restart() -> void:
	HitStop.reset()
	if result_screen != null:
		result_screen.hide_result()
	if boss != null:
		boss.reset_fight()
	player.revive(arena.get_spawn_transform())
	state = State.FIGHTING
	restarted.emit()


func _on_player_died(_c: Creature) -> void:
	if state != State.FIGHTING:
		return
	_begin_ending(false, death_slowmo_time)
	player_defeated.emit()


func _on_boss_died() -> void:
	if state != State.FIGHTING:
		return
	_begin_ending(true, victory_slowmo_time)
	boss_defeated.emit()


func _begin_ending(victory: bool, slowmo_time: float) -> void:
	state = State.ENDING
	_victory = victory
	_timer = slowmo_time
	HitStop.set_base_scale(death_slowmo_scale)


func _show_result() -> void:
	HitStop.set_base_scale(1.0)
	if _victory:
		state = State.VICTORY
		if result_screen != null:
			result_screen.show_result(victory_text, victory_color)
			result_screen.set_hint("R: 다시 싸우기")
	else:
		state = State.DEFEAT
		_timer = auto_restart_time
		if result_screen != null:
			result_screen.show_result(defeat_text, defeat_color)
			result_screen.set_hint("R: 바로 재도전")
