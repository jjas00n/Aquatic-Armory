class_name LockOn
extends Node
## 록온: "lockable" 그룹에서 대상을 고르고, 대상 안의 LockOnPoint(부위) 사이를 전환한다.
## 대상이 사라지거나 break_range보다 멀어지면 자동 해제.

signal lock_changed(target: Node3D, point: Node3D)  # 해제 시 둘 다 null

const GROUP: StringName = &"lockable"

## 이 거리 안의 대상만 새로 잡는다
@export var acquire_range: float = 35.0
## 록온 중 이 거리보다 멀어지면 해제
@export var break_range: float = 45.0
## 카메라 정면에서 이 각도 안의 대상을 우선 (밖에 있으면 그 다음 후보)
@export var preferred_angle_deg: float = 70.0
## 마우스를 이만큼(픽셀) 좌우로 밀면 다음 부위로 전환
@export var switch_threshold_px: float = 60.0

var target: Node3D = null
var point: Node3D = null

var _owner_body: Node3D
var _camera: Camera3D
var _switch_accum: float = 0.0


func setup(owner_body: Node3D, camera: Camera3D) -> void:
	_owner_body = owner_body
	_camera = camera


func is_locked() -> bool:
	return target != null


func get_point_position() -> Vector3:
	return point.global_position if point != null else Vector3.ZERO


func toggle() -> void:
	if is_locked():
		release()
	else:
		acquire()


## 가장 가까운 대상을 잡는다. 카메라 정면 쪽(preferred_angle) 대상 우선.
func acquire() -> bool:
	var origin: Vector3 = _owner_body.global_position
	var forward: Vector3 = -_camera.global_basis.z if _camera != null else -_owner_body.global_basis.z
	var best: Node3D = null
	var best_score: float = INF
	for node: Node in get_tree().get_nodes_in_group(GROUP):
		var t: Node3D = node as Node3D
		if t == null or t == _owner_body or get_points(t).is_empty():
			continue
		var to_t: Vector3 = t.global_position - origin
		var dist: float = to_t.length()
		if dist > acquire_range:
			continue
		var angle: float = rad_to_deg(forward.angle_to(to_t)) if dist > 0.01 else 0.0
		# 정면 각도 밖이면 거리 점수에 큰 페널티 → 정면 후보가 없을 때만 선택됨
		var score: float = dist + (1000.0 if angle > preferred_angle_deg else 0.0)
		if score < best_score:
			best_score = score
			best = t
	if best == null:
		return false
	target = best
	point = _default_point(best)
	_switch_accum = 0.0
	lock_changed.emit(target, point)
	return true


func release() -> void:
	if target == null and point == null:
		return
	target = null
	point = null
	_switch_accum = 0.0
	lock_changed.emit(null, null)


## 대상의 록온 부위 목록. LockOnPoint가 없으면 대상 자신.
func get_points(t: Node3D) -> Array[Node3D]:
	var all_points: Array[LockOnPoint] = []
	_collect_points(t, all_points)
	var result: Array[Node3D] = []
	for p: LockOnPoint in all_points:
		if p.enabled and p.is_visible_in_tree():
			result.append(p)
	if all_points.is_empty():
		result.append(t)
	return result


func _collect_points(node: Node, out: Array[LockOnPoint]) -> void:
	for child: Node in node.get_children():
		if child is LockOnPoint:
			out.append(child as LockOnPoint)
		_collect_points(child, out)


## 마우스 가로 이동량(픽셀)을 넣으면 임계값마다 화면상 왼쪽/오른쪽 부위로 전환.
func add_switch_input(dx: float) -> void:
	if not is_locked():
		return
	_switch_accum += dx
	if absf(_switch_accum) < switch_threshold_px:
		return
	var dir: int = 1 if _switch_accum > 0.0 else -1
	_switch_accum = 0.0
	switch_point(dir)


## dir = +1 화면 오른쪽 부위, -1 왼쪽 부위. 끝이면 그대로.
func switch_point(dir: int) -> void:
	var points: Array[Node3D] = get_points(target)
	if points.size() < 2:
		return
	if _camera != null:
		points.sort_custom(func(a: Node3D, b: Node3D) -> bool:
			return _camera.unproject_position(a.global_position).x < _camera.unproject_position(b.global_position).x)
	var index: int = points.find(point)
	var next: int = clampi(index + dir, 0, points.size() - 1)
	if next != index:
		point = points[next]
		lock_changed.emit(target, point)


func _default_point(t: Node3D) -> Node3D:
	var points: Array[Node3D] = get_points(t)
	var best: Node3D = points[0]
	for p: Node3D in points:
		if p is LockOnPoint and (best is not LockOnPoint or (p as LockOnPoint).priority > (best as LockOnPoint).priority):
			best = p
	return best


func _physics_process(_delta: float) -> void:
	if target == null:
		return
	if not is_instance_valid(target) or not target.is_inside_tree() or not target.is_in_group(GROUP):
		release()
		return
	if _owner_body.global_position.distance_to(target.global_position) > break_range:
		release()
		return
	# 잡고 있던 부위가 사라지거나 꺼지면 다른 부위로
	var points: Array[Node3D] = get_points(target)
	if points.is_empty():
		release()
	elif point == null or not is_instance_valid(point) or not points.has(point):
		point = _default_point(target)
		lock_changed.emit(target, point)
