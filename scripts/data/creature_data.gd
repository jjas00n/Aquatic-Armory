class_name CreatureData
extends Resource
## 생물 한 종의 모든 수치. 새 생물 = 이 리소스(.tres) 하나 + 무기 씬 + (선택) 모델.
## 플레이어/NPC 공통으로 쓰고, 조종 주체(Controller)만 다르다.

@export_group("Identity")
@export var display_name: String = "Creature"
## 그레이박스 몸통 색 (model_scene이 없을 때만 사용)
@export var body_color: Color = Color(0.55, 0.6, 0.7)
## 실제 모델(.glb 등). 비어 있으면 캡슐+원뿔 그레이박스를 쓴다.
@export var model_scene: PackedScene

@export_group("Body")
## 레벨 1일 때의 몸 크기 배율 (Model·충돌·허트박스에 균일 적용)
@export_range(0.1, 20.0, 0.05) var base_size: float = 1.0
@export var max_health: float = 100.0

@export_group("Movement")
@export var max_speed: float = 12.0
@export var acceleration: float = 20.0
## 물 저항 (클수록 손 뗐을 때 빨리 멈춤)
@export var water_drag: float = 2.0
## 선회 속도 (rad/s 기준 배율)
@export var turn_speed: float = 3.0

@export_group("Dash & Stamina")
@export var dash_speed: float = 25.0
## 대시 시작 비용 (이만큼 있어야 시작 가능)
@export var dash_stamina_cost: float = 10.0
## 대시 유지 중 초당 소모
@export var dash_stamina_drain: float = 40.0
## 한 번에 유지할 수 있는 최대 시간 (초). 떼면 그 전에 중단.
@export var dash_max_duration: float = 1.5
## 대시가 끝난 뒤 다시 시작할 수 있을 때까지 (초)
@export var dash_cooldown: float = 0.5
@export var max_stamina: float = 100.0
@export var stamina_regen: float = 20.0

@export_group("Combat")
## WeaponBase를 상속한 무기 씬. WeaponMount 아래에 생성된다.
@export var weapon_scene: PackedScene
@export var base_attack: float = 10.0

@export_group("Food")
## 먹이 등급 (클수록 상위 포식자). 먹을 수 있는 사체 판정에 사용.
@export_range(0, 10) var food_tier: int = 1
## 이 생물의 사체를 다 먹었을 때 얻는 XP
@export var xp_value: float = 20.0

@export_group("Growth")
@export_range(1, 20) var max_level: int = 5
## 레벨 1 → 2에 필요한 XP
@export var xp_to_level_2: float = 100.0
## 레벨마다 필요 XP 배율
@export var xp_growth: float = 1.5
## 레벨당 크기 증가 비율 (0.25 = 레벨마다 +25%)
@export var size_per_level: float = 0.25
@export var health_per_level: float = 25.0
@export var attack_per_level: float = 5.0
## 레벨당 선회력 감소 비율 (0.1 = 레벨마다 -10%)
@export_range(0.0, 0.5, 0.01) var turn_penalty_per_level: float = 0.1
