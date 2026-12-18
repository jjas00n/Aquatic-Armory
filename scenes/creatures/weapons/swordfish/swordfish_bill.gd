class_name SwordfishBill
extends WeaponBase
## 황새치 부리 (DESIGN.md 4장 · 4-1).
##   공격        : 좌우 베기 3연타 (각 타 히트 판정 뒤 chain_start부터 다음 타, 끝난 뒤 combo_window 동안도 이어짐)
##   special (Q) : 돌진 베기 (속도 보너스 — 대시하다 쓰면 더 셈)
##   베기 → S     : 회전 후퇴 (Helix Retreat) — 360° 스핀하며 뒤로 6m, 무적. 록온 중 "뒤" = 대상 반대쪽
##   … → 공격     : 역류 찌르기 (Riptide Lunge) — 후퇴 0.2초 후 ~ 후퇴 이동 끝 + 0.25초 안에 공격
## 후퇴는 회피(Space)·대시로 캔슬 불가 (기술 자체가 회피).

@export var slashes: Array[WeaponMove] = []
@export var dash_slash: WeaponMove
@export var helix_retreat: WeaponMove
@export var riptide_lunge: WeaponMove

@export_group("Combo Windows (초)")
## 베기가 끝난 뒤 다음 타로 이어 갈 수 있는 시간
@export var combo_window: float = 0.4
## 베기 히트 판정이 끝난 뒤 S(회전 후퇴)를 받는 시간
@export var retreat_window: float = 0.35
## 후퇴 시작 후 이 시점부터 찌르기 입력을 받음
@export var lunge_window_start: float = 0.2
## 후퇴 "이동"이 끝난 뒤 이만큼 더 찌르기 입력을 받음
@export var lunge_window_after: float = 0.25

var _slash_index: int = -1      # 진행 중인 베기 (-1 = 베기 아님)
var _next_slash: int = 0        # 콤보 창 안에서 다음에 나갈 베기
var _combo_timer: float = 0.0
var _retreat_timer: float = 0.0
var _retreat_opened: bool = false
var _lunge_timer: float = 0.0   # 후퇴가 끝난 뒤 남은 찌르기 창


func get_moves() -> Dictionary[StringName, WeaponMove]:
	var moves: Dictionary[StringName, WeaponMove] = {}
	for i: int in slashes.size():
		moves[StringName("slash_%d" % (i + 1))] = slashes[i]
	moves[&"dash_slash"] = dash_slash
	moves[&"helix_retreat"] = helix_retreat
	moves[&"riptide_lunge"] = riptide_lunge
	return moves


func _physics_process(delta: float) -> void:
	super(delta)
	_combo_timer = maxf(0.0, _combo_timer - delta)
	_lunge_timer = maxf(0.0, _lunge_timer - delta)
	# S 입력 창: 베기 히트 판정이 끝난 순간부터 retreat_window 동안 (동작이 끝난 뒤에도 남음)
	if _slash_index >= 0 and current_move != null and not _retreat_opened and move_time >= current_move.active_end:
		_retreat_opened = true
		_retreat_timer = retreat_window
	elif _retreat_timer > 0.0:
		_retreat_timer = maxf(0.0, _retreat_timer - delta)


# --- 입력 → 동작 ----------------------------------------------------------------------

func can_attack() -> bool:
	return super() and has_stamina_for(_pick_attack())


func _perform_attack() -> void:
	var move: WeaponMove = _pick_attack()
	if move == riptide_lunge:
		_start(move, -1)
	else:
		_start(move, slashes.find(move))


func can_special() -> bool:
	return super() and _can_follow_up() and has_stamina_for(dash_slash)


func _perform_special() -> void:
	_start(dash_slash, -1)


func try_back() -> bool:
	if _retreat_timer <= 0.0 or helix_retreat == null or not _is_owner_free():
		return false
	# 베기 중(히트 판정 뒤) 또는 베기가 막 끝난 직후만
	if current_move != null and _slash_index < 0:
		return false
	if not has_stamina_for(helix_retreat):
		return false
	_start(helix_retreat, -1)
	return true


## 지금 공격 입력으로 나갈 동작 (없으면 null)
func _pick_attack() -> WeaponMove:
	if current_move == helix_retreat and helix_retreat != null:
		return riptide_lunge if move_time >= lunge_window_start else null
	if current_move == null and _lunge_timer > 0.0:
		return riptide_lunge
	if slashes.is_empty():
		return null
	if current_move == null:
		return slashes[_next_slash if _combo_timer > 0.0 else 0]
	if _slash_index >= 0 and _slash_index + 1 < slashes.size() and _in_chain():
		return slashes[_slash_index + 1]
	return null


## 아무것도 안 하는 중이거나, 베기 후반(연계 구간)
func _can_follow_up() -> bool:
	return current_move == null or (_slash_index >= 0 and _in_chain())


func _in_chain() -> bool:
	return current_move != null and current_move.chain_start >= 0.0 and move_time >= current_move.chain_start


func _start(move: WeaponMove, slash_index: int) -> void:
	if not start_move(move):
		return
	_slash_index = slash_index
	_retreat_opened = false
	_retreat_timer = 0.0
	_combo_timer = 0.0
	_lunge_timer = 0.0


func _on_move_finished(move: WeaponMove) -> void:
	if _slash_index >= 0:
		var next: int = _slash_index + 1
		_next_slash = next if next < slashes.size() else 0
		_combo_timer = combo_window if next < slashes.size() else 0.0
	elif move == helix_retreat:
		# 찌르기 창 = 후퇴 이동 끝 + lunge_window_after (동작 길이를 넘는 만큼 남김)
		_lunge_timer = maxf(0.0, helix_retreat.move_time + lunge_window_after - helix_retreat.duration)
	_slash_index = -1


func cancel() -> void:
	super()
	_slash_index = -1
	_retreat_timer = 0.0
	_combo_timer = 0.0
	_lunge_timer = 0.0


