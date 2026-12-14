class_name Respawner
extends Node
## Người chơi hết máu: ngã ragdoll, khỏi nhóm "player" (quái thôi nhắm vào), đứng dậy xong thì về
## chỗ xuất phát với máu đầy. Dùng timeout phòng khi không bắt được signal `recovered`.

@export var character: Node3D
@export var health: Health
@export var respawn_timeout: float = 7.0

var _spawn: Transform3D
var _waiting: bool = false


func _ready() -> void:
	_spawn = character.global_transform
	health.died.connect(_on_died)
	character.connect(&"recovered", _on_recovered)


func cancel_pending() -> void:
	_waiting = false


func _on_died() -> void:
	_waiting = true
	character.remove_from_group(&"player")
	character.call(&"ragdoll")
	get_tree().create_timer(respawn_timeout).timeout.connect(_respawn)


func _on_recovered() -> void:
	_respawn()


func _respawn() -> void:
	if not _waiting:
		return
	_waiting = false
	character.global_transform = _spawn
	character.set(&"velocity", Vector3.ZERO)
	health.reset()
	character.add_to_group(&"player")
