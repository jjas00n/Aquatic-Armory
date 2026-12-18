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

@export_group("Stamina")
## 공용 스태미나 (대시·회피·공격·특수·가드가 같이 씀)
@export var max_stamina: float = 100.0
## 초당 회복량
@export var stamina_regen: float = 40.0
## 마지막으로 소모한 뒤 회복이 시작되기까지 (초)
@export var stamina_regen_delay: float = 0.6

@export_group("Dash")
## Shift 누르는 동안 고속 수영 (무적 없음)
@export var dash_speed: float = 25.0
## 대시 시작 비용 (이만큼 있어야 시작 가능)
@export var dash_stamina_cost: float = 10.0
## 대시 유지 중 초당 소모 (0이 되면 해제)
@export var dash_stamina_drain: float = 15.0
## 한 번에 유지할 수 있는 최대 시간 (초). 떼면 그 전에 중단.
@export var dash_max_duration: float = 1.5
## 대시가 끝난 뒤 다시 시작할 수 있을 때까지 (초)
@export var dash_cooldown: float = 0.5

@export_group("Dodge")
## Space: 입력 방향(없으면 뒤)으로 순간 돌진 + 무적
@export var dodge_stamina_cost: float = 25.0
@export var dodge_distance: float = 4.0
## 돌진에 걸리는 시간 (초)
@export var dodge_duration: float = 0.25
## 무적 시간 (회피 시작부터, 초)
@export var dodge_iframes: float = 0.2
@export var dodge_cooldown: float = 0.35
## 회피가 끝난 직후 남는 속도 (클수록 미끄러짐)
@export var dodge_exit_speed: float = 3.0

@export_group("Combat")
## WeaponBase를 상속한 무기 씬. WeaponMount 아래에 생성된다.
@export var weapon_scene: PackedScene
@export var base_attack: float = 10.0

@export_group("Heal")
## 아레나마다 회복 횟수 (재시작 시 리셋)
@export var heal_charges: int = 3
## 시전 시간 (초). 맞으면 끊기고 횟수는 이미 소모됨
@export var heal_cast_time: float = 1.0
## 최대 체력 대비 회복량
@export_range(0.0, 1.0, 0.05) var heal_ratio: float = 0.4
## 시전 중 이동 속도 배율
@export_range(0.0, 1.0, 0.05) var heal_move_multiplier: float = 0.5

@export_group("Hit Reaction")
## 경직치가 있는 공격에 맞았을 때 조작 불가 시간 (초)
@export var hitstun_time: float = 0.3
## 넉백 속도 (m/s, 경직치 20 기준. 경직치에 비례 ×0.5~×2)
@export var knockback_speed: float = 8.0
## 맞았을 때 히트스톱 (초, 플레이어만)
@export var hit_stop_on_hurt: float = 0.06
