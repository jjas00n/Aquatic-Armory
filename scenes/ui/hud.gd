class_name HUD
extends CanvasLayer
## 보스전 HUD. BossFight가 bind(player, boss)로 연결한다.
##   좌상단: 체력(피해 잔상) · 스태미나 · 회복 남은 횟수(칸)
##   하단 중앙: 보스 이름 + 체력바(노란 잔상이 천천히 줄어듦) + 얇은 경직 게이지
##   화면 중앙: 조준(1인칭) 중 조준점
##   보스 등장: 이름 크게 2초 (show_boss_intro)
## 록온 마커는 CameraRig의 3D 마커를 그대로 쓴다.

const PIP_FULL: Color = Color(0.35, 1.0, 0.5)
const PIP_EMPTY: Color = Color(0.1, 0.15, 0.12, 0.8)
const PIP_SIZE: Vector2 = Vector2(18, 18)

@export var intro_time: float = 2.0
@export var intro_fade: float = 0.35

var player: Creature
var boss: Boss
var camera_rig: CameraRig

var _pips: Array[ColorRect] = []
var _intro_tween: Tween

@onready var health_bar: GaugeBar = %HealthBar
@onready var stamina_bar: GaugeBar = %StaminaBar
@onready var heal_pips: HBoxContainer = %HealPips
@onready var boss_panel: Control = %BossPanel
@onready var boss_name: Label = %BossName
@onready var boss_bar: GaugeBar = %BossBar
@onready var stagger_bar: GaugeBar = %StaggerBar
@onready var crosshair: Control = %Crosshair
@onready var intro: Control = %Intro
@onready var intro_title: Label = %IntroTitle


func _ready() -> void:
	intro.visible = false
	crosshair.visible = false
	boss_panel.visible = false


func bind(new_player: Creature, new_boss: Boss) -> void:
	player = new_player
	boss = new_boss
	camera_rig = null
	for child: Node in player.get_children():
		if child is CameraRig:
			camera_rig = child as CameraRig
	_build_pips(player.heal.max_charges)
	boss_panel.visible = boss != null
	if boss != null:
		boss_name.text = boss.display_name
	refresh(true)


## 재시작 등 값이 확 바뀔 때 instant = true (잔상 없이)
func refresh(instant: bool = false) -> void:
	if player == null:
		return
	health_bar.set_ratio(player.health.get_ratio(), instant)
	stamina_bar.set_ratio(player.stamina.get_ratio(), instant)
	for i: int in _pips.size():
		_pips[i].color = PIP_FULL if i < player.heal.charges else PIP_EMPTY
	if player.heal.is_casting() and player.heal.charges < _pips.size():
		# 지금 먹고 있는 칸은 진행도만큼 깜빡임
		var k: float = player.heal.get_progress()
		_pips[player.heal.charges].color = PIP_EMPTY.lerp(PIP_FULL, 0.4 + 0.6 * k)
	if boss != null:
		boss_bar.set_ratio(boss.health.get_ratio(), instant)
		stagger_bar.set_ratio(boss.stagger / maxf(1.0, boss.stagger_max), true)
		stagger_bar.blink = boss.state == Boss.State.GROGGY
	crosshair.visible = camera_rig != null and camera_rig.is_first_person()


func _process(_delta: float) -> void:
	refresh()


## 보스 등장: 이름을 크게 intro_time초 동안
func show_boss_intro(title: String) -> void:
	intro_title.text = title
	intro.visible = true
	intro.modulate.a = 0.0
	if _intro_tween != null:
		_intro_tween.kill()
	_intro_tween = create_tween()
	_intro_tween.tween_property(intro, "modulate:a", 1.0, intro_fade)
	_intro_tween.tween_interval(maxf(0.0, intro_time - intro_fade * 2.0))
	_intro_tween.tween_property(intro, "modulate:a", 0.0, intro_fade)
	_intro_tween.tween_callback(func() -> void: intro.visible = false)


func _notification(what: int) -> void:
	# 일시정지 메뉴와 겹치지 않게 등장 이름은 접음
	if what == NOTIFICATION_PAUSED and intro != null and intro.visible:
		if _intro_tween != null:
			_intro_tween.kill()
		intro.visible = false


func is_intro_showing() -> bool:
	return intro.visible


func _build_pips(count: int) -> void:
	for pip: ColorRect in _pips:
		pip.queue_free()
	_pips.clear()
	for i: int in count:
		var pip: ColorRect = ColorRect.new()
		pip.custom_minimum_size = PIP_SIZE
		pip.color = PIP_FULL
		heal_pips.add_child(pip)
		_pips.append(pip)
