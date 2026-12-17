class_name LockOnPoint
extends Marker3D
## 록온 가능한 부위. "lockable" 그룹에 든 노드의 자손으로 둔다 (보스 약점, 머리 등).
## 대상에 LockOnPoint가 하나도 없으면 대상 노드 자체 위치를 노린다.
## 록온 중 마우스 좌우로 같은 대상의 부위 사이를 전환한다.

## 록온 시작 시 기본으로 잡을 우선순위 (높을수록 먼저)
@export var priority: int = 0
## false면 록온 후보에서 제외 (부위 파괴 등)
@export var enabled: bool = true
