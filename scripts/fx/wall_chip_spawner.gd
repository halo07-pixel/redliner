class_name WallChipSpawner
extends RefCounted
## Sinh mảnh đá nhỏ văng khỏi mặt tường khi bay đâm tường (kể cả tường tĩnh không phải
## `DestructibleProp`). Mảnh vào nhóm `prop_debris` chung (trần `MAX_ACTIVE_DEBRIS = 48`) nhưng
## KHÔNG đẩy mảnh vỡ cũ ra: hết chỗ thì bỏ bớt mảnh mới.

const GROUP_WALL_CHIP := &"wall_chip"
## Trần số mảnh tường sống cùng lúc.
const MAX_WALL_CHIPS := 16
const CHIP_LIFE := 1.6
const CHIP_FADE := 0.35
const CHIP_MASS := 6.0
const CHIP_SIZE_MIN := 0.16
const CHIP_SIZE_MAX := 0.34
const SPEED_MIN := 4.0
const SPEED_MAX := 9.0
const SIDE_SPREAD := 3.0
const UP_MIN := 1.5
const UP_MAX := 4.5
const DEFAULT_TINT := Color(0.48, 0.50, 0.58)


## Trả về số mảnh thật sự sinh ra (đã cắt theo ngân sách).
static func spawn(parent: Node, at: Vector3, normal: Vector3, count: int, power: float,
		tint: Color, seed_value: int) -> int:
	if parent == null or not parent.is_inside_tree() or count <= 0:
		return 0
	var tree := parent.get_tree()
	var live_prop := tree.get_nodes_in_group(DestructibleProp.GROUP_PROP_DEBRIS).size()
	var live_chip := tree.get_nodes_in_group(GROUP_WALL_CHIP).size()
	var allowed := mini(count, mini(MAX_WALL_CHIPS - live_chip,
		DestructibleProp.MAX_ACTIVE_DEBRIS - live_prop))
	if allowed <= 0:
		return 0
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var n := normal.normalized() if normal.length_squared() > 0.001 else Vector3.UP
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = 0.9
	for i in allowed:
		var sz := Vector3(rng.randf_range(CHIP_SIZE_MIN, CHIP_SIZE_MAX),
			rng.randf_range(CHIP_SIZE_MIN, CHIP_SIZE_MAX), rng.randf_range(CHIP_SIZE_MIN, CHIP_SIZE_MAX))
		var chip := _build_chip(sz, mat, seed_value + i * 61)
		parent.add_child(chip)
		chip.global_position = at + Vector3(rng.randf_range(-0.3, 0.3),
			rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3))
		chip.linear_velocity = (n * rng.randf_range(SPEED_MIN, SPEED_MAX) + Vector3(
			rng.randf_range(-SIDE_SPREAD, SIDE_SPREAD), rng.randf_range(UP_MIN, UP_MAX),
			rng.randf_range(-SIDE_SPREAD, SIDE_SPREAD))) * power
		chip.angular_velocity = Vector3(rng.randf_range(-8.0, 8.0), rng.randf_range(-8.0, 8.0),
			rng.randf_range(-8.0, 8.0))
		chip.add_to_group(DestructibleProp.GROUP_PROP_DEBRIS)
		chip.add_to_group(GROUP_WALL_CHIP)
	return allowed


static func _build_chip(sz: Vector3, mat: Material, rock_seed: int) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.collision_layer = DestructibleProp.DEBRIS_LAYER
	body.collision_mask = DestructibleProp.DEBRIS_MASK
	body.mass = CHIP_MASS
	body.linear_damp = 0.35
	body.angular_damp = 0.45
	body.continuous_cd = true
	var rock := PhysicsDebris.build_faceted_rock(sz, rock_seed)
	var col := CollisionShape3D.new()
	var conv := ConvexPolygonShape3D.new()
	conv.points = rock["points"] as PackedVector3Array
	col.shape = conv
	body.add_child(col)
	var mi := MeshInstance3D.new()
	mi.mesh = rock["mesh"] as ArrayMesh
	mi.material_override = mat
	body.add_child(mi)
	# Thu nhỏ mesh con, không scale RigidBody3D (tránh cảnh báo Jolt singular basis).
	var tw := body.create_tween()
	tw.tween_interval(CHIP_LIFE)
	tw.tween_callback(func() -> void:
		body.collision_layer = 0
		body.collision_mask = 0
	)
	tw.tween_property(mi, "scale", Vector3.ZERO, CHIP_FADE)
	tw.tween_callback(body.queue_free)
	return body
