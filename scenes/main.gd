extends Node3D
## 메인 씬: 아레나 + 플레이어. 시작 시 플레이어를 아레나 입구(PlayerSpawn)에 둔다.
## (P7 사망 → 즉시 재시작도 여기서 처리 예정)

@onready var arena: Arena = $Arena
@onready var player: Creature = $Player


func _ready() -> void:
	if not player.is_node_ready():
		await player.ready
	player.teleport(arena.get_spawn_transform())
